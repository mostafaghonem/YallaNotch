import Foundation

/// The time left to a prayer as it is shown, rounded up so that it reads zero only at the time.
public enum PrayerCountdown: Equatable, Sendable {
    /// From an hour: hours and minutes.
    case hours(Int, Int)
    /// In the last hour: every second.
    case seconds(Int)

    public init(until target: Date, from now: Date) {
        let left = Self.secondsLeft(until: target, from: now)
        if left >= 3600 {
            let minutes = (left + 59) / 60
            self = .hours(minutes / 60, minutes % 60)
        } else {
            self = .seconds(left)
        }
    }

    /// The whole seconds the words stand for.
    public var length: Int {
        switch self {
        case .hours(let hours, let minutes): hours * 3600 + minutes * 60
        case .seconds(let seconds): seconds
        }
    }

    /// The last ten minutes, when a ring and its figure warn.
    public var isNear: Bool { length <= 600 }

    /// From ten hours, `h:mm` and its unit are wider than a wing of the closed notch, so the hours
    /// alone are shown, rounded up. Nil below that.
    public var wholeHoursForPill: Int? {
        guard case .hours(let hours, let minutes) = self, hours >= 10 else { return nil }
        return minutes == 0 ? hours : hours + 1
    }

    public static func secondsLeft(until target: Date, from now: Date) -> Int {
        // A thousandth off, or a moment meant to be a whole second rounds up past it.
        max(0, Int((target.timeIntervalSince(now) - 0.001).rounded(.up)))
    }

    /// The next moment after `now` at which the countdown reads differently, nil once it is over.
    public static func nextChange(after now: Date, until target: Date) -> Date? {
        let left = secondsLeft(until: target, from: now)
        guard left > 0 else { return nil }
        // The seconds left at which the words next change.
        let turn = left >= 3600 ? max(((left + 59) / 60 - 1) * 60, 3599) : left - 1
        return target.addingTimeInterval(-TimeInterval(turn))
    }
}
