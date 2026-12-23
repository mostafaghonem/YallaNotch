import Foundation

/// Don't Sleep: what was chosen and until when it holds. The end is a date, so that sleep by the
/// lid needs nothing special. A clock set back is clamped to the choice (see `clamp`), and one set
/// forward past the end is ended by `expire`.
public struct KeepAwake: Equatable, Sendable {
    public enum Choice: String, CaseIterable, Sendable {
        case halfHour, hour, twoHours, untilOff

        /// Nil: until turned off.
        public var duration: TimeInterval? {
            switch self {
            case .halfHour: 30 * 60
            case .hour: 60 * 60
            case .twoHours: 2 * 60 * 60
            case .untilOff: nil
            }
        }
    }

    /// The choice made last, which a click turns on again.
    public private(set) var choice: Choice
    public private(set) var isOn = false
    /// Nil while off, and while on until turned off.
    public private(set) var end: Date?

    public init(choice: Choice = .untilOff) {
        self.choice = choice
    }

    public mutating func toggle(now: Date) {
        if isOn { turnOff() } else { choose(choice, now: now) }
    }

    /// Turns on with `choice`, also when it was on already.
    public mutating func choose(_ choice: Choice, now: Date) {
        self.choice = choice
        isOn = true
        end = choice.duration.map { now.addingTimeInterval($0) }
    }

    public mutating func turnOff() {
        isOn = false
        end = nil
    }

    /// A clock set back would stretch the end by the same amount: the end is brought back to the
    /// choice, from now. Nothing changes within the choice, with no end, or when the end has passed.
    public mutating func clamp(now: Date) {
        guard let duration = choice.duration, let end else { return }
        if end.timeIntervalSince(now) > duration {
            self.end = now.addingTimeInterval(duration)
        }
    }

    /// Turns off when the end has passed, and says whether it did.
    public mutating func expire(now: Date) -> Bool {
        guard let end, now >= end else { return false }
        turnOff()
        return true
    }

    /// Nil while off, and while on until turned off.
    public func timeLeft(now: Date) -> TimeInterval? {
        end.map { max(0, $0.timeIntervalSince(now)) }
    }
}

/// The choice between launches. Only the choice: a launch never starts it again by itself.
public struct KeepAwakeStore {
    public static let key = "quickSettings.keepAwake.choice"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var choice: KeepAwake.Choice {
        defaults.string(forKey: Self.key).flatMap(KeepAwake.Choice.init) ?? .untilOff
    }

    public func save(_ choice: KeepAwake.Choice) {
        defaults.set(choice.rawValue, forKey: Self.key)
    }
}
