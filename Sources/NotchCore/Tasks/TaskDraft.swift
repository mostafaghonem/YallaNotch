import Foundation

/// What the input row holds: a task being written, new or an old one being changed.
public struct TaskDraft: Equatable, Sendable {
    public static let longestTitle = 200
    private static let quarterHour = 15
    private static let dayMinutes = 24 * 60

    public var title = ""
    public private(set) var from: ClockTime
    public private(set) var to: ClockTime
    /// The task being changed. Nil for a new one.
    private var original: TaskItem?

    public var editing: UUID? { original?.id }

    /// An hour from the next quarter hour.
    public init(now: Date, calendar: Calendar) {
        from = Self.nextQuarter(after: now, calendar: calendar).time
        to = from.adding(minutes: 60)
    }

    public init(editing task: TaskItem) {
        title = task.title
        from = task.from
        to = task.to
        original = task
    }

    /// The end moves with the start, so that the length stays.
    public mutating func setFrom(_ time: ClockTime) {
        let length = to.minutesOfDay - from.minutesOfDay
        from = time
        to = time.adding(minutes: length)
    }

    /// The task being changed was ticked or unticked meanwhile, and saving must not take that back.
    public mutating func noteDone(_ isDone: Bool) {
        original?.isDone = isDone
    }

    public mutating func setTo(_ time: ClockTime) {
        to = time
    }

    /// The task to save, or nil while there is no title. A new one is for today. A changed one keeps
    /// its day, unless it is one left from earlier and is given new times, which brings it to today.
    public func task(now: Date, calendar: Calendar, isEarlier: Bool) -> TaskItem? {
        guard let title = Self.cleaned(title) else { return nil }
        let today = TaskDay(now, calendar: calendar)
        guard var task = original else {
            // Just before midnight a time of the morning means the one to come.
            let next = Self.nextQuarter(after: now, calendar: calendar)
            let day = next.day > today && from.hour < 12 ? next.day : today
            return TaskItem(title: title, day: day, from: from, to: to)
        }
        if isEarlier && (from != task.from || to != task.to) { task.day = today }
        task.title = title
        task.from = from
        task.to = to
        return task
    }

    /// One line, without space around it, and not endless. Nil when nothing can be seen of it.
    public static func cleaned(_ title: String) -> String? {
        let line = title.split(whereSeparator: \.isNewline).joined(separator: " ")
        let trimmed = String(line.trimmingCharacters(in: .whitespaces).prefix(longestTitle))
        let unseen = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        return trimmed.unicodeScalars.allSatisfy(unseen.contains) ? nil : trimmed
    }

    private static func nextQuarter(after now: Date, calendar: Calendar) -> (day: TaskDay, time: ClockTime) {
        let parts = gregorian(in: calendar).dateComponents([.hour, .minute], from: now)
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let next = (minutes / quarterHour + 1) * quarterHour
        var day = TaskDay(now, calendar: calendar)
        if next >= dayMinutes,
            let tomorrow = gregorian(in: calendar).date(byAdding: .day, value: 1, to: now) {
            day = TaskDay(tomorrow, calendar: calendar)
        }
        return (day, ClockTime.midnight.adding(minutes: next))
    }
}
