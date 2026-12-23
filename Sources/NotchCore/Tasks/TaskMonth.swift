import Foundation

/// A month of the calendar tasks are written in (Gregorian), for picking a day.
public struct TaskMonth: Hashable, Comparable, Sendable {
    public let year, month: Int

    public init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    public init(containing day: TaskDay) {
        self.init(year: day.year, month: day.month)
    }

    public var first: TaskDay { TaskDay(year: year, month: month, day: 1) }

    public func adding(months: Int) -> TaskMonth {
        let total = year * 12 + month - 1 + months
        return TaskMonth(year: total / 12, month: total % 12 + 1)
    }

    public static func < (lhs: TaskMonth, rhs: TaskMonth) -> Bool {
        lhs.first < rhs.first
    }

    /// Six rows of seven, with nil where the month has no day. `firstWeekday` counts from Sunday, 1.
    public func weeks(firstWeekday: Int) -> [[TaskDay?]] {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard let noon = utc.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)),
            let days = utc.range(of: .day, in: .month, for: noon)
        else { return [] }
        let blanks = (utc.component(.weekday, from: noon) - firstWeekday + 7) % 7
        let cells: [TaskDay?] = Array(repeating: nil, count: blanks)
            + days.map { TaskDay(year: year, month: month, day: $0) }
        return (0..<6).map { row in
            (0..<7).map { column in
                let index = row * 7 + column
                return index < cells.count ? cells[index] : nil
            }
        }
    }

    /// Days before today take nothing new: only the day an edited task already has.
    public static func canChoose(_ day: TaskDay, today: TaskDay, own: TaskDay?) -> Bool {
        day >= today || day == own
    }
}
