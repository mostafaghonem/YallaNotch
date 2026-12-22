import Foundation

extension ClockTime {
    /// Minutes after midnight.
    public var minutesOfDay: Int { hour * 60 + minute }

    /// Goes round midnight, either way.
    public func adding(minutes: Int) -> ClockTime {
        let day = 24 * 60
        let total = ((minutesOfDay + minutes) % day + day) % day
        return ClockTime(hour: total / 60, minute: total % 60) ?? self
    }

    /// This time on 1 January 2001 in GMT, a day without clock changes, for a control that wants a date.
    public var pickerDate: Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(minutesOfDay * 60))
    }

    /// The time of day a picker date stands for.
    public init?(pickerDate: Date) {
        let minutes = Int((pickerDate.timeIntervalSinceReferenceDate / 60).rounded(.down))
        let day = 24 * 60
        let total = (minutes % day + day) % day
        self.init(hour: total / 60, minute: total % 60)
    }
}
