import Foundation

/// When music holds the pill: while it plays, and for a while after it is paused.
public struct MusicPill: Equatable, Sendable {
    public static let linger: TimeInterval = 10

    /// Nil when music does not ask for the pill.
    public private(set) var activatedAt: Date?
    /// When to ask again, while paused and still shown.
    public private(set) var deadline: Date?
    private var playingSource: String?

    public init() {}

    /// `source` tells players apart, so that a paused one taking over is not mistaken for a pause.
    public mutating func update(isPlaying: Bool, source: String, now: Date) {
        if isPlaying {
            activatedAt = activatedAt ?? now
            deadline = nil
            playingSource = source
        } else if source != playingSource {
            clear()
        } else if let deadline {
            if now >= deadline { clear() }
        } else {
            deadline = now + Self.linger
        }
    }

    public mutating func clear() {
        self = MusicPill()
    }
}
