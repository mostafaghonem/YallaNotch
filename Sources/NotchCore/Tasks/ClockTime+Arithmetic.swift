import Foundation

extension ClockTime {
    public static let midnight = ClockTime(minutesAfterMidnight: 0)

    /// Minutes after midnight.
    public var minutesOfDay: Int { hour * 60 + minute }

    /// Goes round midnight, either way.
    public func adding(minutes: Int) -> ClockTime {
        ClockTime(minutesAfterMidnight: minutesOfDay + minutes)
    }

    /// This time on 1 January 2001 in GMT, a day without clock changes, for a control that wants a date.
    public var pickerDate: Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(minutesOfDay * 60))
    }

    /// The time of day a picker date stands for.
    public init(pickerDate: Date) {
        self.init(minutesAfterMidnight: Int((pickerDate.timeIntervalSinceReferenceDate / 60).rounded(.down)))
    }
}
