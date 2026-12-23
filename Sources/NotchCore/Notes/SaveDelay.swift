import Foundation

/// When typed text is saved: half a second after the last change. The caller saves at `deadline`,
/// and also at once when the tab or the panel closes, another note is chosen or the app quits.
public struct SaveDelay: Equatable, Sendable {
    public static let wait: TimeInterval = 0.5

    /// Nil when nothing waits to be saved.
    public private(set) var deadline: Date?

    public init() {}

    public mutating func typed(now: Date) {
        deadline = now.addingTimeInterval(Self.wait)
    }

    /// Saved, by the deadline or before it.
    public mutating func saved() {
        deadline = nil
    }
}
