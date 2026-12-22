import Foundation

/// The first line of a rollout file.
public struct CodexMeta: Equatable, Sendable {
    public let id: String
    public let folder: String?
    public let isSubagent: Bool

    public init(id: String, folder: String?, isSubagent: Bool) {
        self.id = id
        self.folder = folder
        self.isSubagent = isSubagent
    }
}

public enum CodexFormats {
    /// What the end of a rollout file says.
    public struct Latest: Equatable, Sendable {
        /// Nil when the start of the turn is further back than what was read.
        public let isRunning: Bool?
        public let step: SessionStep?

        public init(isRunning: Bool?, step: SessionStep?) {
            self.isRunning = isRunning
            self.step = step
        }
    }

    /// A turn that says it runs while its file has stood still this long has no known state.
    public static let staleAfter: TimeInterval = 600

    /// The titles of `session_index.jsonl`: the last entry for an id wins.
    public static func titles(_ index: Data) -> [String: String] {
        var titles: [String: String] = [:]
        for line in index.split(separator: UInt8(ascii: "\n")) {
            guard let entry = jsonObject(Data(line)), let id = entry["id"] as? String,
                let title = oneLine(entry["thread_name"])
            else { continue }
            titles[id] = title
        }
        return titles
    }

    public static func meta(_ line: Data) -> CodexMeta? {
        guard let entry = jsonObject(line), entry["type"] as? String == "session_meta",
            let payload = entry["payload"] as? [String: Any], let id = oneLine(payload["id"])
        else { return nil }
        let source = payload["source"] as? [String: Any]
        return CodexMeta(
            id: id, folder: folderName(payload["cwd"]),
            isSubagent: payload["thread_source"] as? String == "subagent" || source?["subagent"] != nil)
    }

    /// Walks back to the latest turn event, keeping the latest tool call after it.
    public static func latest(in lines: [Data]) -> Latest? {
        var step: SessionStep?
        for line in lines.reversed() {
            guard let entry = jsonObject(line), let payload = entry["payload"] as? [String: Any],
                let type = payload["type"] as? String
            else { continue }
            switch (entry["type"] as? String, type) {
            case ("event_msg", "task_started"):
                return Latest(isRunning: true, step: step)
            case ("event_msg", "task_complete"), ("event_msg", "turn_aborted"):
                return Latest(isRunning: false, step: nil)
            case ("response_item", _):
                step = step ?? self.step(type: type, payload: payload)
            default:
                continue
            }
        }
        return step.map { Latest(isRunning: nil, step: $0) }
    }

    public static func state(isRunning: Bool?, changed: Date, now: Date) -> SessionState? {
        guard let isRunning else { return nil }
        guard isRunning else { return .idle }
        return now.timeIntervalSince(changed) > staleAfter ? nil : .working
    }

    private static func step(type: String, payload: [String: Any]) -> SessionStep? {
        switch type {
        case "local_shell_call": return .running
        case "web_search_call": return .searching
        case "function_call", "custom_tool_call":
            let name = payload["name"] as? String ?? ""
            guard name == "exec" else { return step(tool: name) }
            // A script that calls the tools. Only the first one's name is taken from it.
            let script = payload["input"] as? String ?? ""
            guard let call = script.range(of: "tools.") else { return .running }
            return step(tool: String(script[call.upperBound...].prefix { $0.isLetter || $0 == "_" }))
        default: return nil
        }
    }

    private static func step(tool: String) -> SessionStep {
        switch tool {
        case "shell", "shell_command", "exec_command", "write_stdin": .running
        case "apply_patch": .editing
        case "view_image": .reading
        case "web__run": .searching
        default: .usingTool
        }
    }
}
