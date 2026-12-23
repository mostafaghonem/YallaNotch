import Foundation

/// The tools whose sessions can be read.
public enum AgentTool: String, CaseIterable, Sendable {
    case claude, codex
}

/// Nil, where a state is expected, means it is not known. It is never guessed.
public enum SessionState: Sendable {
    case working, waiting, idle
}

/// How one session can be asked to end. Nil, where this is expected, means it cannot.
public enum SessionStop: Equatable, Sendable {
    /// The tool's own command, with its short id.
    case background(id: String)
    /// The process of a session in a terminal or an app.
    case process(pid: Int32)
}

/// What a session is doing now: the tool's own summary of the step, or a general line by kind.
/// Never a command, a path, a prompt or an answer.
public enum SessionStep: Equatable, Sendable {
    case described(String)
    case reading, editing, searching, running, usingTool
}

/// One running session, as a row shows it.
public struct AgentSession: Equatable, Sendable, Identifiable {
    /// The tool and its own id for the session.
    public let id: String
    public let tool: AgentTool
    public let title: String?
    /// The last part of the folder the session works in.
    public let folder: String?
    public let state: SessionState?
    public let step: SessionStep?
    /// The latest change to the session's log, or its start where there is no log.
    public let changedAt: Date
    public let pid: Int32?
    public let stop: SessionStop?

    public init(
        id: String, tool: AgentTool, title: String?, folder: String?, state: SessionState?, step: SessionStep?,
        changedAt: Date, pid: Int32?, stop: SessionStop? = nil
    ) {
        self.id = id
        self.tool = tool
        self.title = title
        self.folder = folder
        self.state = state
        self.step = step
        self.changedAt = changedAt
        self.pid = pid
        self.stop = stop
    }

    /// The same session when nothing is known of what it does.
    var withoutState: AgentSession {
        AgentSession(
            id: id, tool: tool, title: title, folder: folder, state: nil, step: nil, changedAt: changedAt, pid: pid,
            stop: stop)
    }
}

/// What one refresh found.
public struct SessionScan: Equatable, Sendable {
    public let sessions: [AgentSession]
    /// Tools that are installed and could not be read.
    public let unreadable: [AgentTool]

    public init(sessions: [AgentSession], unreadable: [AgentTool]) {
        self.sessions = sessions
        self.unreadable = unreadable
    }
}

/// Where sessions come from. Reading changes nothing.
public protocol SessionReader: Sendable {
    func read(now: Date) async -> SessionScan
}

/// Text from another program, made fit for one line: white space and control characters become
/// single spaces. Nil when nothing is left.
func oneLine(_ value: Any?) -> String? {
    guard let text = value as? String else { return nil }
    let words = text.prefix(1000).split { character in
        character.isWhitespace || character.unicodeScalars.allSatisfy { $0.properties.generalCategory == .control }
    }
    let line = words.joined(separator: " ")
    return line.isEmpty ? nil : String(line.prefix(200))
}

/// The last part of a path, by its text alone: the folder itself is never looked at.
func folderName(_ value: Any?) -> String? {
    guard let path = value as? String else { return nil }
    let name = (path as NSString).lastPathComponent
    return name == "/" ? nil : oneLine(name)
}

/// One line of a log as an object. Nil for a broken or half-written one.
func jsonObject(_ line: Data) -> [String: Any]? {
    (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
}
