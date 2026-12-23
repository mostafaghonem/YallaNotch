import Foundation

/// One entry of `claude agents --json`.
public struct ClaudeAgent: Equatable, Sendable {
    public let id: String
    public let title: String?
    public let folder: String?
    public let state: SessionState?
    public let pid: Int32?
    public let startedAt: Date?
    public let stop: SessionStop?

    public init(
        id: String, title: String?, folder: String?, state: SessionState?, pid: Int32?, startedAt: Date?,
        stop: SessionStop? = nil
    ) {
        self.id = id
        self.title = title
        self.folder = folder
        self.state = state
        self.pid = pid
        self.startedAt = startedAt
        self.stop = stop
    }
}

public enum ClaudeAgents {
    /// Interactive sessions have `status`, background ones `state`. Waiting wins over either, and a
    /// value that is not known here gives no state.
    public static func state(status: String?, state: String?) -> SessionState? {
        let values = [status, state]
        if values.contains("blocked") || values.contains("waiting") { return .waiting }
        for value in values {
            if value == "busy" || value == "working" { return .working }
            if value == "idle" { return .idle }
        }
        return nil
    }

    /// The sessions in the command's output, which may have a notice before or after the array.
    /// Nil when there is no array of sessions: an error, a cut-off answer or a changed format.
    public static func parse(_ output: Data) -> [ClaudeAgent]? {
        let bytes = [UInt8](output)
        guard let end = bytes.lastIndex(of: UInt8(ascii: "]")) else { return nil }
        let starts = bytes[...end].indices.filter { bytes[$0] == UInt8(ascii: "[") }
        for start in starts.prefix(50) {
            guard let array = (try? JSONSerialization.jsonObject(with: Data(bytes[start...end]))) as? [Any] else {
                continue
            }
            // A stopped one can still be listed for a moment, and is no running session.
            let running = array.filter { ($0 as? [String: Any])?["state"] as? String != "stopped" }
            let agents = running.compactMap(agent)
            return agents.isEmpty && !running.isEmpty ? nil : agents
        }
        return nil
    }

    private static func agent(_ entry: Any) -> ClaudeAgent? {
        guard let entry = entry as? [String: Any] else { return nil }
        let pid = (entry["pid"] as? Int).flatMap(Int32.init(exactly:))
        guard let id = oneLine(entry["sessionId"]) ?? oneLine(entry["id"]) ?? pid.map({ "pid-\($0)" }) else {
            return nil
        }
        let started = (entry["startedAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
        return ClaudeAgent(
            id: id, title: oneLine(entry["name"]), folder: folderName(entry["cwd"]),
            state: state(status: entry["status"] as? String, state: entry["state"] as? String),
            pid: pid, startedAt: started, stop: stop(of: entry, pid: pid))
    }

    /// Only an entry with its own `sessionId` can be found again, so only such an entry can be
    /// stopped. The values are checked as they came, before anything tidies them.
    private static func stop(of entry: [String: Any], pid: Int32?) -> SessionStop? {
        guard oneLine(entry["sessionId"]) != nil else { return nil }
        switch entry["kind"] as? String {
        case "background":
            guard let id = entry["id"] as? String, isShortID(id) else { return nil }
            return .background(id: id)
        case "interactive":
            guard let pid, pid > 1 else { return nil }
            return .process(pid: pid)
        default:
            return nil
        }
    }

    /// It becomes an argument of `claude stop`: it must not look like an option.
    private static func isShortID(_ id: String) -> Bool {
        !id.isEmpty && !id.hasPrefix("-") && id.unicodeScalars.allSatisfy {
            $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_")
        }
    }
}

public enum ClaudeTranscript {
    public enum Latest: Equatable, Sendable {
        case step(SessionStep)
        /// A prompt came after the last step, so that step is not what is happening now.
        case newTurn
    }

    /// The newest of the two in these lines of a transcript, oldest first. Nil when neither is there.
    public static func latest(in lines: [Data]) -> Latest? {
        for line in lines.reversed() {
            guard let entry = jsonObject(line), entry["isSidechain"] as? Bool != true,
                let message = entry["message"] as? [String: Any]
            else { continue }
            let blocks = message["content"] as? [[String: Any]] ?? []
            switch entry["type"] as? String {
            case "assistant":
                if let call = blocks.last(where: { $0["type"] as? String == "tool_use" }) {
                    return .step(step(of: call))
                }
            case "user":
                let isText = message["content"] is String || blocks.contains { $0["type"] as? String == "text" }
                let isOwn = entry["isMeta"] as? Bool != true && entry["isCompactSummary"] as? Bool != true
                if isText && isOwn && entry["toolUseResult"] == nil { return .newTurn }
            default:
                continue
            }
        }
        return nil
    }

    /// Only these say in `description` what the step is. In other tools the field can be anything.
    private static let describing: Set<String> = ["Bash", "PowerShell", "Agent", "Task", "Monitor"]

    private static func step(of call: [String: Any]) -> SessionStep {
        let name = call["name"] as? String ?? ""
        let input = call["input"] as? [String: Any]
        if describing.contains(name), let text = oneLine(input?["description"]) { return .described(text) }
        return switch name {
        case "Read", "NotebookRead": .reading
        case "Edit", "MultiEdit", "Write", "NotebookEdit": .editing
        case "Grep", "Glob", "WebSearch", "ToolSearch": .searching
        case "Bash", "PowerShell": .running
        default: .usingTool
        }
    }
}
