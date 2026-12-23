import Foundation

/// The scale a length is set along: 0 to 60 minutes, or 0 to 180. Places run from 0 to 1.
public struct TimerRuler: Equatable, Sendable {
    public struct Tick: Equatable, Sendable {
        public let minute: Int
        public let place: Double
        /// Drawn larger, with its number.
        public let isMajor: Bool
    }

    public static let small = TimerRuler(maxMinutes: 60)
    public static let large = TimerRuler(maxMinutes: 180)

    public let maxMinutes: Int

    private init(maxMinutes: Int) {
        self.maxMinutes = maxMinutes
    }

    /// The scale for a session of this length. Chosen by the length and not by the time left, so
    /// that it does not change while a timer runs.
    public init(lengthSeconds: Int) {
        self = lengthSeconds > Self.small.maxMinutes * 60 ? .large : .small
    }

    public func place(ofSeconds seconds: TimeInterval) -> Double {
        min(max(0, seconds / TimeInterval(maxMinutes * 60)), 1)
    }

    /// The length at a place: whole minutes, fives on the large scale, and never less than one.
    public func minutes(at place: Double) -> Int {
        let step = self == .large ? 5 : 1
        let minutes = min(max(0, place), 1) * Double(maxMinutes)
        return max(1, Int((minutes / Double(step)).rounded()) * step)
    }

    public var ticks: [Tick] {
        let step = self == .large ? 5 : 1
        let major = self == .large ? 15 : 5
        return stride(from: 0, through: maxMinutes, by: step).map {
            Tick(minute: $0, place: Double($0) / Double(maxMinutes), isMajor: $0 % major == 0)
        }
    }
}

/// One drag along the ruler. It keeps the scale it began with, so that nothing moves under the
/// pointer: the other scale can only come once the drag is over.
public struct TimerRulerDrag: Equatable, Sendable {
    public let ruler: TimerRuler
    private let limits: ClosedRange<Int>

    public init(lengthSeconds: Int, limits: ClosedRange<Int>) {
        ruler = TimerRuler(lengthSeconds: lengthSeconds)
        self.limits = limits
    }

    /// The minutes at a place, which is below 0 or above 1 beyond the ends, within what the
    /// session allows.
    public func minutes(at place: Double) -> Int {
        min(max(ruler.minutes(at: place), limits.lowerBound), limits.upperBound)
    }
}
