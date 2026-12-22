import Foundation

/// What is playing on the Mac, as the adapter last told it.
public struct NowPlayingState: Equatable, Sendable {
    public var title: String
    /// Empty when the player gives none.
    public var artist: String
    public var album: String
    /// Nil when unknown, as for live radio.
    public var duration: TimeInterval?
    /// The position at `timestamp`, not now. See `elapsed(at:)`.
    public var elapsed: TimeInterval
    public var timestamp: Date
    public var playbackRate: Double
    public var isPlaying: Bool
    /// The app that plays. For a helper process, the app it belongs to.
    public var bundleIdentifier: String?
    public var artwork: Data?
    /// Until then, artwork may still be on its way. See `artwork(at:)`.
    public var artworkDeadline: Date?
    public var canSkipForward: Bool
    public var canSkipBack: Bool
    var allowsSeeking: Bool

    public init(
        title: String, artist: String = "", album: String = "", duration: TimeInterval? = nil,
        elapsed: TimeInterval = 0, timestamp: Date, playbackRate: Double = 1, isPlaying: Bool = false,
        bundleIdentifier: String? = nil, artwork: Data? = nil, artworkDeadline: Date? = nil,
        canSkipForward: Bool = true, canSkipBack: Bool = true, allowsSeeking: Bool = true
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.elapsed = elapsed
        self.timestamp = timestamp
        self.playbackRate = playbackRate
        self.isPlaying = isPlaying
        self.bundleIdentifier = bundleIdentifier
        self.artwork = artwork
        self.artworkDeadline = artworkDeadline
        self.canSkipForward = canSkipForward
        self.canSkipBack = canSkipBack
        self.allowsSeeking = allowsSeeking
    }

    /// Seeking needs a track of known length as well as the player's leave.
    public var canSeek: Bool { allowsSeeking && duration != nil }

    /// Whether this is another track than `other`. The adapter's item identifiers change too
    /// often to tell.
    public func isSameTrack(as other: NowPlayingState) -> Bool {
        title == other.title && artist == other.artist && album == other.album
    }

    public func elapsed(at date: Date) -> TimeInterval {
        let moved = isPlaying ? date.timeIntervalSince(timestamp) * playbackRate : 0
        let position = max(0, elapsed + moved)
        return duration.map { min(position, $0) } ?? position
    }

    /// The artwork to show at `date`. After a line that lost it, the old one stays for a moment.
    public func artwork(at date: Date) -> Data? {
        if let artworkDeadline, date >= artworkDeadline { return nil }
        return artwork
    }

    /// True while there is no picture yet and it is too early to say there is none.
    public func isAwaitingArtwork(at date: Date) -> Bool {
        guard artwork == nil, let artworkDeadline else { return false }
        return date < artworkDeadline
    }
}
