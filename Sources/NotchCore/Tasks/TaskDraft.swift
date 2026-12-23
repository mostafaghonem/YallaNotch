import Foundation

/// What the input row holds: a task being written, new or an old one being changed.
public struct TaskDraft: Equatable, Sendable {
    public static let longestTitle = 200
    private static let quarterHour = 15

    public var title = ""
    public private(set) var from: ClockTime
    public private(set) var to: ClockTime
    /// The task being changed. Nil for a new one.
    private var original: TaskItem?
    /// The day the owner chose. Nil until one is picked, and then the day is kept as it is.
    public private(set) var pickedDay: TaskDay?

    public var editing: UUID? { original?.id }

    /// An hour from the next quarter hour.
    public init(now: Date, calendar: Calendar) {
        from = Self.nextQuarter(after: now, calendar: calendar)
        to = from.adding(minutes: 60)
    }

    public init(editing task: TaskItem) {
        title = task.title
        from = task.from
        to = task.to
        original = task
    }

    public mutating func pick(_ day: TaskDay?) {
        pickedDay = day
    }

    /// The day the row shows: the picked one, else the task's own when it is being changed, else today.
    public func shownDay(now: Date, calendar: Calendar) -> TaskDay {
        pickedDay ?? original?.day ?? TaskDay(now, calendar: calendar)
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

    /// What saving the row gives.
    public struct Saving: Equatable, Sendable {
        public let task: TaskItem
        /// Its time had passed today, so it was put on tomorrow. The person is told.
        public let isMovedToTomorrow: Bool
    }

    /// The task to save, or nil while there is no title. A picked day is kept as it is. Without one, a
    /// new task, and one left from earlier that is given new times, is for today, or for tomorrow when
    /// those times are over today. Any other changed task keeps its day.
    public func saving(now: Date, calendar: Calendar, isEarlier: Bool) -> Saving? {
        guard let title = Self.cleaned(title) else { return nil }
        let today = TaskDay(now, calendar: calendar)
        var task = original ?? TaskItem(title: title, day: today, from: from, to: to)
        let isToBePlaced = original.map { isEarlier && (from != $0.from || to != $0.to) } ?? true
        task.title = title
        task.from = from
        task.to = to
        if let pickedDay {
            task.day = pickedDay
            return Saving(task: task, isMovedToTomorrow: false)
        }
        var isMoved = false
        if isToBePlaced {
            task.day = today
            if let end = task.interval(in: calendar)?.end, end <= now,
                let next = gregorian(in: calendar).date(byAdding: .day, value: 1, to: now) {
                task.day = TaskDay(next, calendar: calendar)
                isMoved = true
            }
        }
        return Saving(task: task, isMovedToTomorrow: isMoved)
    }

    /// One line, without space around it, and not endless. Nil when nothing can be seen of it.
    public static func cleaned(_ title: String) -> String? {
        let line = title.split(whereSeparator: \.isNewline).joined(separator: " ")
        let trimmed = String(line.trimmingCharacters(in: .whitespaces).prefix(longestTitle))
        let unseen = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        return trimmed.unicodeScalars.allSatisfy(unseen.contains) ? nil : trimmed
    }

    private static func nextQuarter(after now: Date, calendar: Calendar) -> ClockTime {
        let parts = gregorian(in: calendar).dateComponents([.hour, .minute], from: now)
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return ClockTime.midnight.adding(minutes: (minutes / quarterHour + 1) * quarterHour)
    }
}
