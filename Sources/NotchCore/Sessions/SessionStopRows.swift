import Foundation

/// What the rows say about stopping: the one open question, and what came of the earlier ones.
public struct SessionStopRows: Equatable, Sendable {
    public struct Question: Equatable, Sendable {
        /// The session as the owner saw it when asking.
        public let session: AgentSession
        public let askedAt: Date
    }

    public enum Note: Equatable, Sendable {
        /// The time is that of the request, and nil while it is still being made.
        case stopping(since: Date?)
        case stillRunning
        case failed
        /// It is not as it was when the question was asked, so it was left alone.
        case changed
        case ended(since: Date)
    }

    public static let questionLimit: TimeInterval = 30
    public static let stoppingLimit: TimeInterval = 10
    /// How long a row that ended under a question stays to say so.
    public static let endedLimit: TimeInterval = 4

    public private(set) var question: Question?
    /// By row id.
    public private(set) var notes: [String: Note] = [:]

    public init() {}

    /// The list must not move under a question, nor lose a row that has to say what became of it.
    public var holdsList: Bool {
        question != nil || notes.values.contains { if case .ended = $0 { true } else { false } }
    }

    public func isStopping(_ id: String) -> Bool {
        if case .stopping = notes[id] { true } else { false }
    }

    /// Opens the question on this row, and closes it on any other.
    public mutating func ask(_ session: AgentSession, now: Date) {
        guard session.stop != nil, !isStopping(session.id) else { return }
        notes[session.id] = nil
        question = Question(session: session, askedAt: now)
    }

    public mutating func keep() {
        question = nil
    }

    /// The owner said Stop: the session to stop. Nil when no question is open, so once only.
    public mutating func confirm() -> AgentSession? {
        guard let session = question?.session else { return nil }
        question = nil
        notes[session.id] = .stopping(since: nil)
        return session
    }

    public mutating func finished(_ id: String, _ result: SessionStopResult, now: Date) {
        guard isStopping(id) else { return }
        notes[id] = switch result {
        case .requested: .stopping(since: now)
        case .alreadyGone: .ended(since: now)
        case .changed: .changed
        case .failed: .failed
        }
    }

    /// The rows after a refresh.
    public mutating func update(rows: [SessionRow], unreadable: [AgentTool], now: Date) {
        let byID = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        if let asked = question?.session {
            let row = byID[asked.id]
            if row == nil || row?.isGone == true {
                question = nil
                notes[asked.id] = .ended(since: now)
            } else if row?.session.stop != asked.stop {
                question = nil
                notes[asked.id] = .changed
            }
        }
        for (id, note) in notes {
            if let row = byID[id] {
                // A gone row only stays to say that it ended.
                if case .ended = note { continue }
                if row.isGone { notes[id] = nil }
            } else if !unreadable.contains(.claude) {
                // Missing from a list that could not be read is not gone.
                notes[id] = nil
            }
        }
    }

    public mutating func tick(now: Date) {
        if let question, now >= question.askedAt.addingTimeInterval(Self.questionLimit) { self.question = nil }
        for (id, note) in notes {
            switch note {
            case .stopping(let since?) where now >= since.addingTimeInterval(Self.stoppingLimit):
                notes[id] = .stillRunning
            case .ended(let since) where now >= since.addingTimeInterval(Self.endedLimit):
                notes[id] = nil
            default:
                continue
            }
        }
    }

    /// When `tick` next has something to do.
    public var deadline: Date? {
        var ends = notes.values.compactMap { note -> Date? in
            switch note {
            case .stopping(let since): since?.addingTimeInterval(Self.stoppingLimit)
            case .ended(let since): since.addingTimeInterval(Self.endedLimit)
            default: nil
            }
        }
        if let question { ends.append(question.askedAt.addingTimeInterval(Self.questionLimit)) }
        return ends.min()
    }
}
