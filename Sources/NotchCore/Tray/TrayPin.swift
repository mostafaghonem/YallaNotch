/// Why the tray holds the surface open. The shell takes one answer per module, so the reasons are
/// combined here. Each reason has sessions: the late end of an old one releases nothing.
public struct TrayPin: Equatable, Sendable {
    public enum Reason: Sendable {
        case incomingDrag, outgoingDrag, airDrop
    }

    public struct Session: Equatable, Sendable {
        let reason: Reason
        let number: Int
    }

    private var sessions: [Reason: Int] = [:]
    private var count = 0

    public init() {}

    public var isPinned: Bool { !sessions.isEmpty }

    public mutating func begin(_ reason: Reason) -> Session {
        count += 1
        sessions[reason] = count
        return Session(reason: reason, number: count)
    }

    public mutating func end(_ session: Session) {
        if sessions[session.reason] == session.number { sessions[session.reason] = nil }
    }

    public mutating func end(_ reason: Reason) {
        sessions[reason] = nil
    }

    public mutating func releaseAll() {
        sessions = [:]
    }
}
