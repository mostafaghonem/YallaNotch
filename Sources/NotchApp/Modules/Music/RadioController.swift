import AppKit
import Network
import NotchCore
import Observation

/// Carries out what `RadioState` decides: the stream, the wait for the next change, and the watch
/// on the network, which runs only while the radio is wanted.
@Observable
final class RadioController {
    private(set) var state = RadioState()
    /// Told when what there is to say about the radio changes, not at each try.
    @ObservationIgnored var statusChanged: ((RadioState.Status) -> Void)?

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var player: (attempt: Int, stream: RadioPlayer)?
    @ObservationIgnored private var network: Task<Void, Never>?
    @ObservationIgnored private var sleep: Task<Void, Never>?
    @ObservationIgnored private let deadline = DeadlineTask()

    init(settings: AppSettings) {
        self.settings = settings
    }

    var status: RadioState.Status { state.status }

    /// Of the radio alone, from 0 to 1.
    var volume: Double {
        get { settings.radioVolume }
        set {
            settings.radioVolume = newValue
            player?.stream.volume = Float(settings.radioVolume)
        }
    }

    func start() {
        Chimes.prayerSoundChanged = { [weak self] in self?.send($0 ? .adhanBegan : .adhanEnded) }
        let sleeps = NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.willSleepNotification)
            .map { _ in () }
        sleep = Task { [weak self] in
            for await _ in sleeps {
                self?.send(.slept)
            }
        }
    }

    /// Ends everything before it returns: this is how quitting stops the radio.
    func shutDown() {
        // Nothing is announced on the way out.
        statusChanged = nil
        Chimes.prayerSoundChanged = nil
        sleep?.cancel()
        sleep = nil
        send(.stop)
    }

    func send(_ event: RadioState.Event) {
        var new = state
        new.handle(event, at: Date())
        let isNews = new.status.textKey != status.textKey
        if new != state { state = new }
        carryOut()
        if isNews { statusChanged?(status) }
    }

    private func carryOut() {
        if player?.attempt != state.attempt {
            player?.stream.close()
            player = nil
            if let attempt = state.attempt, let url = URL(string: RadioState.address) {
                let stream = RadioPlayer(url: url, volume: Float(settings.radioVolume)) { [weak self] report in
                    self?.send(report.event(of: attempt))
                }
                player = (attempt, stream)
            }
        }
        if !state.isOn {
            network?.cancel()
            network = nil
        } else if network == nil {
            // A new one each time: a cancelled monitor does not start again.
            network = Task { [weak self] in
                for await path in NWPathMonitor() {
                    guard !Task.isCancelled else { return }
                    self?.send(.network(isUp: path.status == .satisfied))
                }
            }
        }
        deadline.schedule(state.deadline) { [weak self] in self?.send(.tick) }
    }
}

extension RadioPlayer.Report {
    fileprivate func event(of attempt: Int) -> RadioState.Event {
        switch self {
        case .started: .started(attempt: attempt)
        case .stalled: .stalled(attempt: attempt)
        case .failed: .failed(attempt: attempt)
        // Only the player now open can say so: a closed one says nothing.
        case .paused: .stop
        }
    }
}

extension RadioState.Status {
    /// The words for it, in the Music table. One for all the tries after a failure.
    var textKey: String {
        switch self {
        case .off: "radio.status.off"
        case .connecting: "radio.status.connecting"
        case .playing: "radio.status.live"
        case .reconnecting: "radio.status.reconnecting"
        case .adhan: "radio.status.adhan"
        case .offline: "radio.status.offline"
        case .unreachable: "radio.status.unreachable"
        }
    }

    /// Given up, until the network comes back or the owner tries again.
    var isFailure: Bool { self == .offline || self == .unreachable }
}

#if DEBUG
extension RadioController {
    /// Puts it in the state that `events` lead to, without opening a stream or watching anything.
    /// A `tick` happens when it is due.
    func rehearse(_ events: [RadioState.Event], at date: Date) {
        for event in events {
            state.handle(event, at: event == .tick ? state.deadline ?? date : date)
        }
    }
}
#endif
