import CoreFoundation
import Foundation

actor MCPSession {
    private typealias Object = [String: Any]
    private static let modern = "2026-07-28"
    private static let legacy = "2025-11-25"
    private static let revisions = [modern, legacy]
    private static let capabilities = ["tools": [String: String]()]
    private let serverInfo: [String: String]
    private let send: @Sendable (MCPRequest, UInt64) async -> MCPReply
    private enum Phase { case fresh, initializing, ready }
    private var phase = Phase.fresh
    private var pending: [ID: Task<Void, Never>] = [:]

    init(version: String, send: @escaping @Sendable (MCPRequest, UInt64) async -> MCPReply) {
        serverInfo = ["name": "YallaNotch", "version": version]
        self.send = send
    }

    func handle(_ line: Data, receivedAt: UInt64 = mach_continuous_time()) async -> Data? {
        await withCheckedContinuation { continuation in
            submit(line, receivedAt: receivedAt) { continuation.resume(returning: $0) }
        }
    }

    /// Await submit in read order. Enqueue each non-nil reply on the stdout writer
    /// from this serialized callback. A suspended bridge never blocks the reader.
    func submit(
        _ line: Data, receivedAt: UInt64, complete: @escaping @Sendable (Data?) -> Void
    ) {
        guard line.count <= MCPFraming.requestLimit else { return complete(nil) }
        guard String(data: line, encoding: .utf8) != nil,
              let json = try? JSONSerialization.jsonObject(with: line, options: .fragmentsAllowed)
        else { return complete(Self.error(-32700, "Parse error")) }
        guard let message = json as? Object, message["jsonrpc"] as? String == "2.0",
              let method = message["method"] as? String,
              message["result"] == nil, message["error"] == nil
        else { return complete(Self.error(-32600, "Invalid Request")) }

        let params = message["params"] as? Object
        guard let rawID = message["id"] else {
            if method == "notifications/cancelled", let id = ID(params?["requestId"]) {
                pending[id]?.cancel()
            } else if method == "notifications/initialized", phase == .initializing,
                      message["params"] == nil || params != nil {
                phase = .ready
            }
            return complete(nil)
        }
        guard let id = ID(rawID), pending[id] == nil else {
            return complete(Self.error(-32600, "Invalid Request"))
        }
        guard message["params"] == nil || params != nil else {
            return complete(Self.error(-32602, "Invalid params", id))
        }
        let fields = params ?? [:]
        let meta = fields["_meta"] as? Object
        let revision = meta?["io.modelcontextprotocol/protocolVersion"]
        let modern = revision != nil
        func invalid() -> Data? { Self.error(-32602, "Invalid params", id) }
        if let revision {
            guard let requested = revision as? String else { return complete(invalid()) }
            guard requested == Self.modern else {
                return complete(Self.error(-32022, "Unsupported protocol version", id,
                    data: ["supported": Self.revisions, "requested": requested]))
            }
            guard meta?["io.modelcontextprotocol/clientCapabilities"] is Object else { return complete(invalid()) }
        } else if (fields["_meta"] != nil && meta == nil)
                    || meta?["io.modelcontextprotocol/clientCapabilities"] != nil
                    || meta?["io.modelcontextprotocol/clientInfo"] != nil {
            return complete(invalid())
        }

        let request: MCPRequest
        switch method {
        case "initialize" where !modern:
            guard phase == .fresh, fields["protocolVersion"] is String, fields["capabilities"] is Object,
                  let client = fields["clientInfo"] as? Object, client["name"] is String,
                  client["version"] is String else { return complete(invalid()) }
            phase = .initializing
            return complete(result(["protocolVersion": Self.legacy, "capabilities": Self.capabilities,
                                    "serverInfo": serverInfo], id, modern: false))
        case "ping":
            return complete(result([:], id, modern: modern))
        case "server/discover":
            guard modern else { return complete(invalid()) }
            return complete(result(["supportedVersions": Self.revisions, "capabilities": Self.capabilities],
                                   id, modern: true, cacheable: true))
        case "tools/list":
            guard modern || phase == .ready else { return complete(invalid()) }
            request = .list
        case "tools/call":
            guard modern || phase == .ready, let name = fields["name"] as? String,
                  MCPTools.names.contains(name) else { return complete(invalid()) }
            guard let args = (fields["arguments"] ?? Object()) as? Object,
                  let bytes = try? JSONSerialization.data(withJSONObject: args)
            else { return complete(toolError(.invalidInput, id, modern: modern)) }
            request = .call(name: name, arguments: bytes)
        default:
            return complete(Self.error(-32601, "Method not found", id))
        }

        pending[id] = Task {
            defer { pending[id] = nil }
            guard !Task.isCancelled else { return complete(nil) }
            let reply = await send(request, receivedAt)
            guard !Task.isCancelled else { return complete(nil) }
            complete(response(reply, for: request, id: id, modern: modern))
        }
    }

    private func response(_ reply: MCPReply, for request: MCPRequest, id: ID, modern: Bool) -> Data? {
        if request == .list {
            let tools: [Object]
            switch reply {
            case .failure(.unavailable):
                tools = []
            case .success(let bytes):
                guard let schemas = try? JSONSerialization.jsonObject(with: bytes) as? [Object],
                      !schemas.isEmpty, schemas.allSatisfy(Self.isToolSchema)
                else { return Self.error(-32603, "Internal error", id) }
                tools = schemas
            case .failure:
                return Self.error(-32603, "Internal error", id)
            }
            return result(["tools": tools], id, modern: modern, cacheable: true)
                ?? Self.error(-32603, MCPFailure.tooLarge.rawValue, id)
        }
        switch reply {
        case .success(let bytes):
            guard let text = String(data: bytes, encoding: .utf8) else {
                return Self.error(-32603, "Invalid reply", id)
            }
            return result(["content": [["type": "text", "text": text]]], id, modern: modern)
                ?? toolError(.tooLarge, id, modern: modern)
        case .failure(.unknownTool):
            return Self.error(-32602, "Invalid params", id)
        case .failure(let reason):
            return toolError(reason, id, modern: modern)
        }
    }

    private static func isToolSchema(_ tool: Object) -> Bool {
        guard let name = tool["name"] as? String, MCPTools.names.contains(name),
              let schema = tool["inputSchema"] as? Object else { return false }
        return schema["type"] as? String == "object"
    }

    private func toolError(_ reason: MCPFailure, _ id: ID, modern: Bool) -> Data? {
        let text = reason == .outcomeUnknown ? "outcomeUnknown: Check state before retrying." : reason.rawValue
        return result(["isError": true, "content": [["type": "text", "text": text]]], id, modern: modern)
    }

    private func result(_ fields: Object, _ id: ID, modern: Bool, cacheable: Bool = false) -> Data? {
        var result = fields
        if modern {
            result["resultType"] = "complete"
            result["_meta"] = ["io.modelcontextprotocol/serverInfo": serverInfo]
            if cacheable {
                result["ttlMs"] = 0
                result["cacheScope"] = "private"
            }
        }
        return Self.encode(["jsonrpc": "2.0", "id": id.value, "result": result])
    }

    private static func error(_ code: Int, _ message: String, _ id: ID? = nil, data: Object? = nil) -> Data? {
        var error: Object = ["code": code, "message": message]
        error["data"] = data
        return encode(["jsonrpc": "2.0", "id": id?.value ?? NSNull(), "error": error])
    }

    private static func encode(_ object: Object) -> Data? {
        guard let bytes = try? JSONSerialization.data(withJSONObject: object),
              bytes.count <= MCPFraming.frameLimit else { return nil }
        return bytes
    }

    private enum ID: Hashable {
        case string(String), integer(Int)

        init?(_ value: Any?) {
            if let text = value as? String {
                self = .string(text)
            } else if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                      let integer = Int(exactly: number), number.decimalValue == Decimal(integer) {
                self = .integer(integer)
            } else {
                return nil
            }
        }

        var value: Any {
            switch self {
            case .string(let text): text
            case .integer(let number): number
            }
        }
    }
}
