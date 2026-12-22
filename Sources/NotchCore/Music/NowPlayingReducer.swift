import Foundation

/// Builds the state from the lines of `stream --micros`. A full line replaces everything; a diff
/// changes the keys it names, and `null` removes one.
public struct NowPlayingReducer: Sendable {
    /// The players send artwork after the rest of a track, so its absence means nothing at first.
    public static let artworkGrace: TimeInterval = 1
    private static let seekCommand = 24

    /// Nil when nothing is playing.
    public private(set) var state: NowPlayingState?
    private var fields = Fields()

    public init() {}

    /// False when the line is not one of the stream's, which leaves the state as it was.
    @discardableResult
    public mutating func apply(_ line: Data, now: Date) -> Bool {
        guard let message = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
            message["type"] as? String == "data",
            let payload = message["payload"] as? [String: Any]
        else { return false }
        let isDiff = message["diff"] as? Bool ?? false
        let previous = state
        if !isDiff { fields = Fields() }
        fields.merge(payload)
        state = makeState(after: previous, payload: payload, now: now)
        return true
    }

    private mutating func makeState(
        after previous: NowPlayingState?, payload: [String: Any], now: Date
    ) -> NowPlayingState? {
        guard let title = fields.title, !title.isEmpty else { return nil }
        var new = NowPlayingState(
            title: title, artist: fields.artist ?? "", album: fields.album ?? "",
            duration: fields.duration.flatMap { $0 > 0 ? $0 / 1_000_000 : nil },
            elapsed: (fields.elapsed ?? 0) / 1_000_000,
            timestamp: fields.timestamp.map { Date(timeIntervalSince1970: $0 / 1_000_000) } ?? now,
            playbackRate: fields.playbackRate ?? 1,
            isPlaying: fields.isPlaying ?? false,
            bundleIdentifier: fields.parentBundleIdentifier ?? fields.bundleIdentifier,
            artwork: fields.artwork,
            canSkipForward: allows(MediaCommand.next.rawValue),
            canSkipBack: allows(MediaCommand.previous.rawValue),
            allowsSeeking: allows(Self.seekCommand))

        // Playing or pausing can be told without a new position. Then the position is the one
        // reached now, or the pause would be counted as playback, or playback lost.
        if let previous, previous.isSameTrack(as: new), previous.isPlaying != new.isPlaying,
            payload["elapsedTimeMicros"] == nil, payload["timestampEpochMicros"] == nil
        {
            new.elapsed = previous.elapsed(at: now)
            new.timestamp = now
            if new.isPlaying && new.playbackRate == 0 { new.playbackRate = 1 }
            fields.elapsed = new.elapsed * 1_000_000
            fields.timestamp = now.timeIntervalSince1970 * 1_000_000
            fields.playbackRate = new.playbackRate
        }

        // A diff that renames the track leaves the last track's picture behind.
        if let previous, !previous.isSameTrack(as: new), payload["artworkData"] == nil {
            new.artwork = nil
            fields.artwork = nil
        }

        if new.artwork == nil {
            let isSameTrack = previous.map { $0.isSameTrack(as: new) } ?? false
            if isSameTrack, let previous {
                new.artwork = previous.artwork
                // The grace runs from when it was first missed, not from the latest line.
                new.artworkDeadline = previous.artworkDeadline
                    ?? (previous.artwork == nil ? nil : now + Self.artworkGrace)
            } else {
                new.artworkDeadline = now + Self.artworkGrace
            }
        }
        return new
    }

    /// As `send` itself decides: a command must be listed and enabled. With no list at all the
    /// system cannot say, and nothing is held back.
    private func allows(_ command: Int) -> Bool {
        fields.commands?[command] ?? (fields.commands == nil)
    }
}

private struct Fields: Sendable {
    var title: String?
    var artist: String?
    var album: String?
    var duration: Double?
    var elapsed: Double?
    var timestamp: Double?
    var playbackRate: Double?
    var isPlaying: Bool?
    var bundleIdentifier: String?
    var parentBundleIdentifier: String?
    var artwork: Data?
    var commands: [Int: Bool]?

    mutating func merge(_ payload: [String: Any]) {
        // A key that is present and `null` fails the cast, which removes the value.
        func set<Value>(_ key: String, _ field: inout Value?) {
            if let value = payload[key] { field = value as? Value }
        }
        set("title", &title)
        set("artist", &artist)
        set("album", &album)
        set("durationMicros", &duration)
        set("elapsedTimeMicros", &elapsed)
        set("timestampEpochMicros", &timestamp)
        set("playbackRate", &playbackRate)
        set("playing", &isPlaying)
        set("bundleIdentifier", &bundleIdentifier)
        set("parentApplicationBundleIdentifier", &parentBundleIdentifier)
        if let value = payload["artworkData"] {
            artwork = (value as? String).flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) }
        }
        if let value = payload["supportedCommands"] {
            commands = (value as? [[String: Any]]).map { list in
                list.reduce(into: [:]) { result, command in
                    if let id = command["id"] as? Int { result[id] = command["enabled"] as? Bool ?? false }
                }
            }
        }
    }
}
