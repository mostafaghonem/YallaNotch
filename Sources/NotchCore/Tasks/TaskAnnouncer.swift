import Foundation

/// Which starts have not been announced yet. Each is announced once, whatever the clock, the time
/// zone or an edit of the title does afterwards.
public struct TaskAnnouncer: Sendable {
    /// What was announced, in wall-clock terms: the same task at the same day and time of day is
    /// the same start, in any time zone.
    private struct Start: Hashable {
        let task: UUID
        let day: TaskDay
        let from: ClockTime
    }

    /// Starts up to here have been looked at.
    private var mark: Date
    private var announced: Set<Start> = []

    /// Nothing that started by `launch` is ever announced.
    public init(after launch: Date) {
        mark = launch
    }

    /// The tasks to announce now, in order. Call it before every change to the list, with the list
    /// as it was, and again whenever the clock may have reached a start.
    public mutating func due(_ plan: TaskPlan, now: Date, calendar: Calendar) -> [TaskItem] {
        let started = plan.started(after: mark, upTo: now, calendar: calendar)
        // Also backwards, or a clock that was ahead would silence everything until it catches up.
        mark = now
        return started.filter { announced.insert(Start(task: $0.id, day: $0.day, from: $0.from)).inserted }
    }

    /// The date of the alert: the start, from which it may wait two minutes. A start noticed later
    /// than that, as after sleep, is dated when noticed.
    public static func alertDate(start: Date, noticed: Date) -> Date {
        noticed.timeIntervalSince(start) <= AlertKind.taskStarted.longestWait ? start : noticed
    }
}
