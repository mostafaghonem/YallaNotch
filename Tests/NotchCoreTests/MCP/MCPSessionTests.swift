import Foundation
import Testing
@testable import NotchCore

struct MCPSessionTests {
    private typealias Object = [String: Any]
    private let initialize = #"{"jsonrpc":"2.0","id":7,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}"#
    private let initialized = #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#
    private let metadata = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientInfo":{"name":"ExampleClient","version":"1.0.0"},"io.modelcontextprotocol/clientCapabilities":{}}"#

    private func modern(_ method: String, extra: String = "") -> Data {
        Data(#"{"jsonrpc":"2.0","id":"abc","method":"\#(method)","params":{\#(metadata)\#(extra)}}"#.utf8)
    }

    private func result(_ data: Data?) throws -> Object {
        let bytes = try #require(data)
        let response = try #require(JSONSerialization.jsonObject(with: bytes) as? Object)
        #expect(response["jsonrpc"] as? String == "2.0")
        #expect(response["id"] as? String == "abc")
        let result = try #require(response["result"] as? Object)
        #expect(result["resultType"] as? String == "complete")
        let info = (result["_meta"] as? Object)?["io.modelcontextprotocol/serverInfo"] as? [String: String]
        #expect(info == ["name": "YallaNotch", "version": "test"])
        return result
    }

    @Test func legacyInitialization() async throws {
        let s = MCPSession(version: "test") { _ in .failure(.unavailable) }
        let data = await s.handle(Data(initialize.utf8))
        let reply = try JSONSerialization.jsonObject(with: #require(data)) as? Object
        #expect(reply?["id"] as? Int == 7)
        let result = try #require(reply?["result"] as? Object)
        #expect(result["protocolVersion"] as? String == "2025-11-25")
        #expect(result["resultType"] == nil)
        #expect((result["serverInfo"] as? Object)?["name"] as? String == "YallaNotch")
        #expect(await s.handle(Data(initialized.utf8)) == nil)
        let list = await s.handle(Data(#"{"jsonrpc":"2.0","id":0,"method":"tools/list"}"#.utf8))
        let response = try JSONSerialization.jsonObject(with: #require(list)) as? Object
        #expect(((response?["result"] as? Object)?["tools"] as? [Object])?.isEmpty == true)
    }

    @Test func modernDiscoveryAndDirectCall() async throws {
        let discovery = MCPSession(version: "test") { _ in
            Issue.record("Discovery must stay local")
            return .failure(.unavailable)
        }
        let details = try result(await discovery.handle(modern("server/discover")))
        #expect(details["supportedVersions"] as? [String] == ["2026-07-28", "2025-11-25"])
        #expect((details["capabilities"] as? [String: [String: String]]) == ["tools": [:]])
        #expect(details["ttlMs"] as? Int == 0)
        #expect(details["cacheScope"] as? String == "private")

        let schemas = try MCPTools.schemas()
        let direct = MCPSession(version: "test") { request in
            if request == .list { return .success(schemas) }
            #expect(request == .call(name: "stop_focus", arguments: Data("{}".utf8)))
            return .success(Data(#"{"stopped":true}"#.utf8))
        }
        let call = try result(await direct.handle(modern("tools/call", extra: #","name":"stop_focus""#)))
        #expect((call["content"] as? [[String: String]]) == [["type": "text", "text": #"{"stopped":true}"#]])
        let list = try result(await direct.handle(modern("tools/list")))
        #expect((list["tools"] as? [Object])?.count == 6)
        #expect(list["ttlMs"] as? Int == 0)
        #expect(list["cacheScope"] as? String == "private")
    }

    @Test func cancelledCallHasNoReply() async throws {
        let (started, signal) = AsyncStream<Void>.makeStream()
        let session = MCPSession(version: "test") { _ in
            signal.yield()
            try? await Task.sleep(for: .seconds(3))
            #expect(Task.isCancelled)
            return .failure(.unavailable)
        }
        let request = modern("tools/call", extra: #","name":"stop_focus""#)
        let pending = Task { await session.handle(request) }
        for await _ in started { break }
        let cancel = Data(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":"abc"}}"#.utf8)
        #expect(await session.handle(cancel) == nil)
        #expect(await pending.value == nil)
        _ = try result(await session.handle(modern("ping")))
    }

    @Test func protocolErrorsAreDistinct() async throws {
        let session = MCPSession(version: "test") { _ in
            Issue.record("Invalid messages must not reach the app")
            return .failure(.unavailable)
        }
        let cases = [
            (Data("{".utf8), -32700),
            (Data("[]".utf8), -32600),
            (Data(#"{"jsonrpc":"2.0","id":true,"method":"ping"}"#.utf8), -32600),
            (Data(#"{"jsonrpc":"2.0","id":1.5,"method":"ping"}"#.utf8), -32600),
            (modern("unknown"), -32601),
            (modern("tools/call", extra: #","name":"delete""#), -32602),
            (Data(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}"#.utf8), -32602),
            (Data(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2099-01-01"}}}"#.utf8), -32022)
        ]
        for (input, code) in cases {
            let data = await session.handle(input)
            let reply = try JSONSerialization.jsonObject(with: #require(data)) as? Object
            let error = try #require(reply?["error"] as? Object)
            #expect(error["code"] as? Int == code)
            if code == -32022 {
                let details = error["data"] as? Object
                #expect(details?["supported"] as? [String] == ["2026-07-28", "2025-11-25"])
                #expect(details?["requested"] as? String == "2099-01-01")
            }
        }
        let notification = Data(#"{"jsonrpc":"2.0","method":"tools/call","params":{"name":"stop_focus"}}"#.utf8)
        #expect(await session.handle(notification) == nil)
    }

    @Test(arguments: [
        MCPReply.failure(.saveFailed),
        .success(Data("malformed".utf8)),
        .success(Data("{}".utf8)),
        .success(Data("[]".utf8)),
        .success(Data(#"[{"name":"get_day"}]"#.utf8))
    ])
    func brokenToolListsReturnInternalError(_ bridgeReply: MCPReply) async throws {
        let session = MCPSession(version: "test") { _ in bridgeReply }
        let data = await session.handle(modern("tools/list"))
        let response = try JSONSerialization.jsonObject(with: #require(data)) as? Object
        #expect(response?["id"] as? String == "abc")
        #expect(response?["result"] == nil)
        let error = try #require(response?["error"] as? Object)
        #expect(error["code"] as? Int == -32603)
        #expect(error["message"] as? String == "Internal error")
        #expect(error["data"] == nil)
    }

    @Test func offlineCallsAreUnavailable() async throws {
        let session = MCPSession(version: "test") { _ in .failure(.unavailable) }
        let list = try result(await session.handle(modern("tools/list")))
        #expect((list["tools"] as? [Object])?.isEmpty == true)
        let call = try result(await session.handle(modern("tools/call", extra: #","name":"stop_focus""#)))
        #expect(call["isError"] as? Bool == true)
        #expect((call["content"] as? [[String: String]])?.first?["text"] == "unavailable")
    }

    @Test func orderedInputAndSafeFailure() async throws {
        let session = MCPSession(version: "test") { request in
            #expect(request == .call(name: "start_focus", arguments: Data(#"{"minutes":25}"#.utf8)))
            return .failure(.timerBusy)
        }
        let (replies, stream) = AsyncStream<Data?>.makeStream()
        let call = Data(#"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"start_focus","arguments":{"minutes":25}}}"#.utf8)
        for line in [Data(initialize.utf8), call, Data(initialized.utf8), call] {
            await session.submit(line) { stream.yield($0) }
        }
        var iterator = replies.makeAsyncIterator()
        _ = await iterator.next()
        let rejected = await iterator.next() ?? nil
        let early = try JSONSerialization.jsonObject(with: #require(rejected)) as? Object
        #expect((early?["error"] as? Object)?["code"] as? Int == -32602)
        let notification = await iterator.next() ?? nil
        #expect(notification == nil)
        let accepted = await iterator.next() ?? nil
        let reply = try JSONSerialization.jsonObject(with: #require(accepted)) as? Object
        let result = try #require(reply?["result"] as? Object)
        #expect(result["resultType"] == nil)
        #expect(result["isError"] as? Bool == true)
        #expect((result["content"] as? [[String: String]])?.first?["text"] == "timerBusy")
    }

    @Test func boundedEncodedReply() async throws {
        let session = MCPSession(version: "test") { _ in .success(Data(repeating: 34, count: 600_000)) }
        let call = try result(await session.handle(modern("tools/call", extra: #","name":"get_day""#)))
        #expect((call["content"] as? [[String: String]])?.first?["text"] == "tooLarge")
    }

    @Test func splitReadsAndOverflow() throws {
        var f = MCPFraming(limit: 4)
        #expect(try f.feed(Data("a".utf8)).isEmpty)
        #expect(try f.feed(Data("b\ncd\n".utf8)) == [Data("ab".utf8), Data("cd".utf8)])
        let bytes = Data("صم".utf8)
        #expect(try f.feed(bytes.prefix(1)).isEmpty)
        #expect(try f.feed(bytes.dropFirst() + Data([13])).isEmpty)
        #expect(try f.feed(Data([10])) == [bytes])
        #expect(throws: MCPFailure.tooLarge) { try f.feed(Data("12345".utf8)) }
        #expect(throws: MCPFailure.tooLarge) { try f.feed(Data("\nok\n".utf8)) }
    }
}
