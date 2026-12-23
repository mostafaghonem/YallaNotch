import Foundation

/// Which tab's name shows under the tab bar. The pointer has to rest for a moment before the first
/// one, and moving to another tab then changes it at once. The caller schedules `deadlineReached`
/// for `deadline`.
public struct TabLabelTimer: Equatable, Sendable {
    public static let delay: TimeInterval = 0.15
    /// Bridges the gap between two tabs, so that the next name does not wait again.
    public static let grace: TimeInterval = 0.1

    public private(set) var shown: ModuleID?
    public private(set) var deadline: Date?
    private var hovered: ModuleID?
    private var focused: ModuleID?

    public init() {}

    public mutating func hover(_ tab: ModuleID, isOver: Bool, now: Date) {
        if isOver {
            hovered = tab
            if shown == nil {
                deadline = now.addingTimeInterval(Self.delay)
            } else {
                shown = tab
                deadline = nil
            }
        } else if hovered == tab {
            hovered = nil
            deadline = shown == nil ? nil : now.addingTimeInterval(Self.grace)
        }
    }

    /// The tab that has keyboard focus, or nil. The pointer, while on a tab, has the last word.
    public mutating func focus(_ tab: ModuleID?, now: Date) {
        focused = tab
        guard hovered == nil else { return }
        shown = tab
        deadline = nil
    }

    public mutating func deadlineReached(now: Date) {
        guard let deadline, now >= deadline else { return }
        self.deadline = nil
        shown = hovered ?? focused
    }
}
