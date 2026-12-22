import AVFoundation
import NotchCore
import Observation

/// Plays the sound of one prayer at a time, the first five minutes of it at most.
@Observable
final class PrayerPlayer {
    private static let longest: TimeInterval = 300
    private nonisolated static let systemSound = URL(filePath: "/System/Library/Sounds/Submarine.aiff")

    private(set) var isPlaying = false
    /// False in snapshots, which open no file and make no sound.
    @ObservationIgnored private let isAudible: Bool
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private let end = DeadlineTask()

    init(isAudible: Bool = true) {
        self.isAudible = isAudible
    }

    func play(_ sound: PrayerSound) {
        stop()
        guard sound != .silent else { return }
        isPlaying = true
        guard isAudible else { return }
        Chimes.prayerBegan()
        loading = Task { [weak self] in
            let loaded = await Self.load(sound)
            // Stopped while the file was being opened.
            guard !Task.isCancelled else { return }
            self?.start(loaded, of: sound)
        }
    }

    func stop() {
        loading?.cancel()
        loading = nil
        end.cancel()
        player?.stop()
        player = nil
        guard isPlaying else { return }
        isPlaying = false
        if isAudible { Chimes.prayerEnded() }
    }

    /// Whether the user's file is there and is audio.
    @concurrent nonisolated static func canPlay(_ bookmark: Data) async -> Bool {
        open(bookmark) != nil
    }

    private func start(_ loaded: AVAudioPlayer?, of sound: PrayerSound) {
        guard let loaded, loaded.play() else {
            // A file that opens and then will not play is replaced by the default, once.
            if sound == .standard { stop() } else { play(.standard) }
            return
        }
        player = loaded
        // Ends a long file, and notices the end of a short one, with room for the output's delay.
        end.schedule(Date(timeIntervalSinceNow: min(loaded.duration + 0.5, Self.longest))) { [weak self] in
            self?.stop()
        }
    }

    /// The user's file, or the default sound when there is none or it cannot be played.
    @concurrent private nonisolated static func load(_ sound: PrayerSound) async -> sending AVAudioPlayer? {
        if case .file(let bookmark, _) = sound, let own = open(bookmark) { return own }
        let player = try? AVAudioPlayer(contentsOf: systemSound)
        // Softly.
        player?.volume = 0.5
        return player
    }

    private nonisolated static func open(_ bookmark: Data) -> AVAudioPlayer? {
        guard let url = PrayerSoundFile.url(for: bookmark), let player = try? AVAudioPlayer(contentsOf: url),
            player.duration > 0
        else { return nil }
        return player
    }
}
