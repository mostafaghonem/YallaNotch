import AVFoundation

/// One connection to a live stream: made for an attempt, closed when the attempt is over. Nothing
/// is kept from one to the next, so it always joins the stream where it is now.
final class RadioPlayer {
    enum Report {
        case started, stalled, failed
    }

    private let player: AVPlayer
    private let item: AVPlayerItem
    private let report: (Report) -> Void
    private var observations: [NSKeyValueObservation] = []
    private var observers: [any NSObjectProtocol] = []
    private var hasStarted = false

    var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }

    init(url: URL, volume: Float, isMuted: Bool = false, report: @escaping (Report) -> Void) {
        // No cookie is kept or sent back: the app's only use of the network is this stream. No header
        // is added that would say who is listening.
        HTTPCookieStorage.shared.cookieAcceptPolicy = .never
        item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        self.report = report
        player.automaticallyWaitsToMinimizeStalling = true
        player.allowsExternalPlayback = false
        player.volume = volume
        player.isMuted = isMuted
        observe()
        player.play()
    }

    /// Ends the connection before it returns, so that quitting the app leaves nothing open.
    func close() {
        observations.forEach { $0.invalidate() }
        observations = []
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    private func observe() {
        // Both are told off the main thread.
        let changed: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in self?.look() }
        }
        observations = [
            player.observe(\.timeControlStatus) { @Sendable _, _ in changed() },
            item.observe(\.status) { @Sendable _, _ in changed() },
        ]
        // A live stream has no end: reaching one is the server closing the connection.
        for name in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: item, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.report(.failed) }
            })
        }
    }

    /// Reads where the player is. Repeats do no harm: `RadioState` takes each only once.
    private func look() {
        guard !observations.isEmpty else { return }
        if item.status == .failed {
            report(.failed)
        } else if player.timeControlStatus == .playing {
            hasStarted = true
            report(.started)
        } else if player.timeControlStatus == .waitingToPlayAtSpecifiedRate && hasStarted {
            report(.stalled)
        }
    }
}
