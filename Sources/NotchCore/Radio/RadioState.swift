import Foundation

/// What the Quran radio is doing, decided from events and the time they happen at. The app keeps
/// one stream open for `attempt` and none while it is nil, and sends `tick` at `deadline`.
public struct RadioState: Equatable, Sendable {
    /// A relay of the station from Cairo. The app plays no other address.
    public static let address = "https://stream.radiojar.com/8s5u5tpdtwzuv"
    /// Connecting or stalled for longer than this is a failure.
    public static let patience: TimeInterval = 15
    public static let retryDelays: [TimeInterval] = [2, 5, 10, 20, 30]
    /// Only a stream that played this long forgets the failures before it. Starting is not
    /// enough: a stream that starts and dies would be tried for ever.
    static let healthyRun: TimeInterval = 30

    public enum Event: Equatable, Sendable {
        case play, stop
        /// Of the attempt with this number. Those of an earlier one change nothing.
        case started(attempt: Int), stalled(attempt: Int), failed(attempt: Int)
        case network(isUp: Bool)
        case slept
        case adhanBegan, adhanEnded
        case otherAudioBegan
        /// The deadline has come.
        case tick
    }

    public enum Status: Equatable, Sendable {
        case off, connecting, playing
        case reconnecting(attempt: Int)
        /// Quiet while the adhan sounds.
        case adhan
        /// Given up: the Mac has no network, or the station does not answer.
        case offline, unreachable
    }

    private enum Phase: Equatable, Sendable {
        case off, opening, playing, stalled, waiting, quiet, failed
    }

    private var phase = Phase.off
    /// The stream that should be open. A number is never used twice.
    public private(set) var attempt: Int?
    public private(set) var deadline: Date?
    public private(set) var turnedOnAt: Date?
    private var lastAttempt = 0
    private var failures = 0
    /// Something has failed since the owner last heard it or asked for it.
    private var isTryingAgain = false
    private var playingSince: Date?
    private var isOnline = true
    private var isAdhanSounding = false

    public init() {}

    /// Whether the owner wants it on, also while it cannot be.
    public var isOn: Bool { phase != .off }

    public var status: Status {
        switch phase {
        case .off: .off
        case .opening: isTryingAgain ? .reconnecting(attempt: failures) : .connecting
        case .playing: .playing
        case .stalled, .waiting: .reconnecting(attempt: failures)
        case .quiet: .adhan
        case .failed: isOnline ? .unreachable : .offline
        }
    }

    public mutating func handle(_ event: Event, at now: Date) {
        switch event {
        case .play:
            guard phase == .off || phase == .failed else { return }
            turnedOnAt = turnedOnAt ?? now
            failures = 0
            isTryingAgain = false
            open(at: now)
        case .stop, .slept, .otherAudioBegan:
            turnOff()
        case .started(let number):
            guard number == attempt, phase == .opening || phase == .stalled else { return }
            phase = .playing
            deadline = nil
            isTryingAgain = false
            playingSince = playingSince ?? now
        case .stalled(let number):
            guard number == attempt, phase == .playing else { return }
            phase = .stalled
            deadline = now + Self.patience
        case .failed(let number):
            guard number == attempt else { return }
            fail(at: now)
        case .network(let isUp):
            guard isOn else { return }
            let cameBack = isUp && !isOnline
            isOnline = isUp
            guard cameBack, phase != .playing, phase != .quiet else { return }
            if phase == .failed { failures = 0 }
            isTryingAgain = true
            open(at: now)
        case .adhanBegan:
            guard !isAdhanSounding else { return }
            isAdhanSounding = true
            if isOn && phase != .failed { open(at: now) }
        case .adhanEnded:
            guard isAdhanSounding else { return }
            isAdhanSounding = false
            guard phase == .quiet else { return }
            failures = 0
            isTryingAgain = false
            open(at: now)
        case .tick:
            guard let deadline, now >= deadline else { return }
            if phase == .waiting { open(at: now) } else { fail(at: now) }
        }
    }

    /// A new stream, live. While the adhan sounds there is none.
    private mutating func open(at now: Date) {
        playingSince = nil
        if isAdhanSounding {
            phase = .quiet
            attempt = nil
            deadline = nil
        } else {
            lastAttempt += 1
            phase = .opening
            attempt = lastAttempt
            deadline = now + Self.patience
        }
    }

    private mutating func fail(at now: Date) {
        if let playingSince, now.timeIntervalSince(playingSince) >= Self.healthyRun { failures = 0 }
        playingSince = nil
        attempt = nil
        isTryingAgain = true
        if failures < Self.retryDelays.count {
            phase = .waiting
            deadline = now + Self.retryDelays[failures]
            failures += 1
        } else {
            phase = .failed
            deadline = nil
        }
    }

    private mutating func turnOff() {
        var off = RadioState()
        off.lastAttempt = lastAttempt
        // The adhan goes on whether the radio does or not.
        off.isAdhanSounding = isAdhanSounding
        self = off
    }
}
