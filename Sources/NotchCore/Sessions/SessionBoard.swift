import Foundation

/// What the tab shows: the rows, held still when they must be, and what they say about stopping.
public struct SessionBoard: Equatable, Sendable {
    public private(set) var rows: [SessionRow] = []
    public private(set) var unreadable: [AgentTool] = []
    public private(set) var stops = SessionStopRows()
    /// False until the first answer.
    public private(set) var isLoaded = false
    private var latest = SessionScan(sessions: [], unreadable: [])
    private var isPointerHeld = false

    public init() {}

    private var isHeld: Bool { isPointerHeld || stops.holdsList }

    public mutating func show(_ scan: SessionScan, now: Date) {
        latest = scan
        isLoaded = true
        merge(now: now)
    }

    public mutating func hold(_ held: Bool, now: Date) {
        guard held != isPointerHeld else { return }
        isPointerHeld = held
        release(now: now)
    }

    public mutating func ask(_ id: String, now: Date) {
        guard let row = rows.first(where: { $0.id == id }), !row.isGone else { return }
        stops.ask(row.session, now: now)
    }

    public mutating func keep(now: Date) {
        stops.keep()
        release(now: now)
    }

    public mutating func confirm(now: Date) -> AgentSession? {
        let session = stops.confirm()
        release(now: now)
        return session
    }

    public mutating func finished(_ id: String, _ result: SessionStopResult, now: Date) {
        stops.finished(id, result, now: now)
    }

    public mutating func tick(now: Date) {
        stops.tick(now: now)
        release(now: now)
    }

    /// Shows the latest answer in its own order, once nothing holds the rows.
    private mutating func release(now: Date) {
        if !isHeld, isLoaded { merge(now: now) }
    }

    private mutating func merge(now: Date) {
        rows = SessionList.merge(shown: rows, fresh: latest.sessions, isHeld: isHeld, unreadable: latest.unreadable)
        // The notice sits above the rows, so it waits too: it would push them from under the pointer.
        if !isHeld || rows.isEmpty { unreadable = latest.unreadable }
        stops.update(rows: rows, unreadable: latest.unreadable, now: now)
    }
}
