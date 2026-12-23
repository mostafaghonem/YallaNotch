import Foundation

/// What other apps are playing, as far as it matters to the radio: the radio pauses what plays
/// when it starts, and stops when something starts to play afterwards.
public struct OtherSound: Sendable {
    /// How long after the pause a report that the same app plays is taken for a late one.
    static let lateReports: TimeInterval = 3

    private var isPlaying = false
    private var source: String?
    private var paused: (source: String?, at: Date)?

    public init() {}

    /// True when something is playing, which the caller then has to pause.
    public mutating func radioStarted(at now: Date) -> Bool {
        paused = isPlaying ? (source, now) : nil
        return isPlaying
    }

    /// Takes every report of another app's track, whether the radio is on or not. True when one
    /// has gone from not playing to playing.
    public mutating func report(isPlaying: Bool, source: String?, at now: Date) -> Bool {
        let began = isPlaying && !self.isPlaying
        self.isPlaying = isPlaying
        self.source = source
        guard began else { return false }
        if let paused, paused.source == source, now.timeIntervalSince(paused.at) < Self.lateReports {
            return false
        }
        return true
    }

    /// Whether a report is about this app, built for release or for development. It is then
    /// not another app's sound, and not a track to show.
    public static func isOwn(_ reported: String?, own: String?) -> Bool {
        func base(_ identifier: String) -> Substring {
            identifier.hasSuffix(".dev") ? identifier.dropLast(4) : identifier[...]
        }
        guard let reported, let own else { return false }
        return base(reported) == base(own)
    }
}
