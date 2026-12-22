/// How many modules hold the surface open. Each passes on only its own changes.
public struct PinCount: Equatable, Sendable {
    private var count = 0

    public init() {}

    public var isPinned: Bool { count > 0 }

    /// Whether `isPinned` changed.
    public mutating func set(_ pinned: Bool) -> Bool {
        let wasPinned = isPinned
        count = max(0, count + (pinned ? 1 : -1))
        return isPinned != wasPinned
    }
}
