import Foundation

/// Whether the surface is held open around the system's permission dialog, which takes the pointer
/// away from it.
public struct AllowPin: Equatable, Sendable {
    /// Time to bring the pointer back after allowing.
    public static let grace: TimeInterval = 5

    public private(set) var isHeld = false
    /// When to let go. Nil while nothing is held, and while the system is still asking.
    public private(set) var deadline: Date?

    public init() {}

    public mutating func asked() {
        isHeld = true
        deadline = nil
    }

    /// Ignored if the tab was hidden since the question.
    public mutating func answered(granted: Bool, now: Date) {
        guard isHeld else { return }
        if granted {
            deadline = now.addingTimeInterval(Self.grace)
        } else {
            release()
        }
    }

    /// The tab went: Escape must still close, and nothing stays on behind it.
    public mutating func hidden() {
        release()
    }

    public mutating func deadlineReached(now: Date) {
        guard let deadline, now >= deadline else { return }
        release()
    }

    private mutating func release() {
        isHeld = false
        deadline = nil
    }
}
