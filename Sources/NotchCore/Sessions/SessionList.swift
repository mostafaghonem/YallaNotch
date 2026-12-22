import Foundation

/// A session in the list on screen.
public struct SessionRow: Equatable, Sendable, Identifiable {
    public let session: AgentSession
    /// It ended while the rows were held still, and only keeps its place.
    public let isGone: Bool
    public var id: String { session.id }

    public init(session: AgentSession, isGone: Bool = false) {
        self.session = session
        self.isGone = isGone
    }
}

public enum SessionList {
    /// Working, then waiting, then idle, then unknown, and the latest change first in each. A
    /// session that appears twice is one row, the latest.
    public static func sorted(_ sessions: [AgentSession]) -> [AgentSession] {
        var seen: Set<String> = []
        return sessions
            .sorted { $0.changedAt == $1.changedAt ? $0.id < $1.id : $0.changedAt > $1.changedAt }
            .filter { seen.insert($0.id).inserted }
            .sorted {
                let ranks = (rank($0.state), rank($1.state))
                if ranks.0 != ranks.1 { return ranks.0 < ranks.1 }
                return $0.changedAt == $1.changedAt ? $0.id < $1.id : $0.changedAt > $1.changedAt
            }
    }

    /// The rows after a refresh. While they are held, under the pointer, none moves or leaves:
    /// each shows what is new, an ended one is marked, and new ones go to the end. A row of a tool
    /// that could not be read is not known to have ended: it only loses its state and line.
    public static func merge(
        shown: [SessionRow], fresh: [AgentSession], isHeld: Bool, unreadable: [AgentTool] = []
    ) -> [SessionRow] {
        let ordered = sorted(fresh)
        guard isHeld else { return ordered.map { SessionRow(session: $0) } }
        let byID = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0) })
        let kept = shown.map { row in
            if let session = byID[row.id] { return SessionRow(session: session) }
            guard unreadable.contains(row.session.tool) else { return SessionRow(session: row.session, isGone: true) }
            return SessionRow(session: row.session.withoutState)
        }
        let known = Set(shown.map(\.id))
        return kept + ordered.filter { !known.contains($0.id) }.map { SessionRow(session: $0) }
    }

    private static func rank(_ state: SessionState?) -> Int {
        switch state {
        case .working: 0
        case .waiting: 1
        case .idle: 2
        case nil: 3
        }
    }
}
