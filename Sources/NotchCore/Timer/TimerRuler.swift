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

/// One drag along the ruler. Holding beyond the right end of the small scale goes over to the large
/// one, which stays until the drag is over.
public struct TimerRulerDrag: Equatable, Sendable {
    public static let holdBeyond: TimeInterval = 0.5

    public private(set) var ruler: TimerRuler
    /// The minutes the pointer is at, within what the session allows.
    public private(set) var minutes: Int
    private let limits: ClosedRange<Int>
    private var beyondSince: Date?

    public init(lengthSeconds: Int, limits: ClosedRange<Int>) {
        ruler = TimerRuler(lengthSeconds: lengthSeconds)
        self.limits = limits
        minutes = lengthSeconds / 60
    }

    /// The pointer is at `place`, which is above 1 beyond the right end.
    public mutating func move(to place: Double, now: Date) {
        if place > 1, ruler == .small, limits.upperBound > TimerRuler.small.maxMinutes {
            if beyondSince == nil { beyondSince = now }
        } else {
            beyondSince = nil
        }
        set(place)
        deadlineReached(now: now)
    }

    /// When a pointer that is held still has been beyond the end long enough.
    public var deadline: Date? {
        beyondSince?.addingTimeInterval(Self.holdBeyond)
    }

    public mutating func deadlineReached(now: Date) {
        guard let deadline, now >= deadline else { return }
        beyondSince = nil
        ruler = .large
        // Still beyond the end, so at the end of the new scale: the marker stays under the pointer.
        set(1)
    }

    private mutating func set(_ place: Double) {
        minutes = min(max(ruler.minutes(at: place), limits.lowerBound), limits.upperBound)
    }
}
