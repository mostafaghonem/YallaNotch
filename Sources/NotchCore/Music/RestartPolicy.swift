import Foundation

/// How long to wait before starting the stream again, and when to stop trying.
public struct RestartPolicy: Equatable, Sendable {
    private static let delays: [TimeInterval] = [1, 2, 4, 8, 16]
    /// A run this long was a working one. Printing a line is not enough: a stream that printed
    /// once and died would then be restarted for ever.
    private static let healthyRun: TimeInterval = 30

    private var failures = 0

    public init() {}

    /// Nil when the adapter should be called unavailable.
    public mutating func delayAfterFailure(ranFor duration: TimeInterval) -> TimeInterval? {
        if duration >= Self.healthyRun { failures = 0 }
        guard failures < Self.delays.count else { return nil }
        defer { failures += 1 }
        return Self.delays[failures]
    }

    public mutating func reset() {
        failures = 0
    }
}
