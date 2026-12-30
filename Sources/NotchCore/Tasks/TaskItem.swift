import Foundation

/// A day without a time: the day a task is for, as the person sees it.
public struct TaskDay: Codable, Hashable, Comparable, Sendable {
    public let year, month, day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day `date` falls on in the zone of `calendar`.
    public init(_ date: Date, calendar: Calendar) {
        let parts = gregorian(in: calendar).dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    public static func < (lhs: TaskDay, rhs: TaskDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

extension TaskDay {
    /// Day arithmetic does not depend on the zone, so it is done at noon in GMT, where no clock change can reach.
    public func adding(days: Int) -> TaskDay {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard
            let noon = utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
            let shifted = utc.date(byAdding: .day, value: days, to: noon)
        else { return self }
        return TaskDay(shifted, calendar: utc)
    }

    /// Nil for a day that does not exist, so that a date that rolled over is not taken for the day asked for.
    public func start(in calendar: Calendar) -> Date? {
        let zone = gregorian(in: calendar)
        guard
            let start = zone.date(from: DateComponents(year: year, month: month, day: day)),
            zone.dateComponents([.year, .month, .day], from: start) == DateComponents(year: year, month: month, day: day)
        else { return nil }
        return start
    }
}

/// A Gregorian calendar in the zone of `calendar`. Days and clock times are always read and built with it,
/// so an Islamic calendar gives the same answers as a Gregorian one in the same zone.
func gregorian(in calendar: Calendar) -> Calendar {
    var result = Calendar(identifier: .gregorian)
    result.timeZone = calendar.timeZone
    return result
}

/// One task of the day list: a title, the day it is for, and the wall-clock times it runs between.
public struct TaskItem: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var day: TaskDay
    public var from, to: ClockTime
    public var isDone: Bool {
        didSet { completedByMCP = nil }
    }
    /// Only an MCP transition to done protects a task from daily cleanup.
    public internal(set) var completedByMCP: Bool?

    public init(id: UUID = UUID(), title: String, day: TaskDay, from: ClockTime, to: ClockTime, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.day = day
        self.from = from
        self.to = to
        self.isDone = isDone
    }

    /// Half-open. `to` at or before `from` means the next day. `nil` only if the day does not exist.
    /// On a clock change a missing time moves forward, and an end before its start is clamped to the start,
    /// so the length is never negative and the end never leaves the day it is on.
    public func interval(in calendar: Calendar) -> DateInterval? {
        let zone = gregorian(in: calendar)
        guard
            let startOfDay = zone.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 0, minute: 0)),
            zone.dateComponents([.year, .month, .day], from: startOfDay) == DateComponents(year: day.year, month: day.month, day: day.day),
            let endDay = zone.date(byAdding: .day, value: to <= from ? 1 : 0, to: startOfDay)
        else { return nil }
        let endParts = zone.dateComponents([.year, .month, .day], from: endDay)
        guard
            let start = zone.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: from.hour, minute: from.minute)),
            let end = zone.date(from: DateComponents(year: endParts.year, month: endParts.month, day: endParts.day, hour: to.hour, minute: to.minute))
        else { return nil }
        return DateInterval(start: start, end: max(start, end))
    }
}
