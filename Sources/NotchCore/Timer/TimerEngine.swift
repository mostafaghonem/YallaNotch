import Foundation

public struct PomodoroConfig: Codable, Equatable, Sendable {
    public var focusSeconds: Int
    public var shortBreakSeconds: Int
    public var longBreakSeconds: Int
    public var sessionsBeforeLongBreak: Int

    public init(
        focusSeconds: Int = 25 * 60, shortBreakSeconds: Int = 5 * 60, longBreakSeconds: Int = 15 * 60,
        sessionsBeforeLongBreak: Int = 4
    ) {
        self.focusSeconds = focusSeconds
        self.shortBreakSeconds = shortBreakSeconds
        self.longBreakSeconds = longBreakSeconds
        self.sessionsBeforeLongBreak = sessionsBeforeLongBreak
    }
}

public enum TimerMode: Equatable, Sendable {
    case countdown(seconds: Int)
    case pomodoro(PomodoroConfig)
}

/// What is being timed.
public enum TimerSession: String, Codable, Sendable {
    case countdown, focus, shortBreak, longBreak
}

public enum TimerStatus: Codable, Equatable, Sendable {
    /// Ready, at the full length of the session.
    case idle
    /// An end date and not a counter, so that sleep needs no special handling.
    case running(end: Date)
    case paused(remaining: TimeInterval)
}

public enum TimerEvent: Equatable, Sendable {
    case finished(TimerSession, seconds: Int)
}

/// A countdown or a Pomodoro cycle. It never reads the time: every call that needs it is given it.
public struct TimerEngine: Codable, Equatable, Sendable {
    public static let countdownMinutes = 1...180

    /// Kept while Pomodoro is chosen, as the cycle is kept while the countdown is.
    public private(set) var countdownSeconds = 25 * 60
    public private(set) var pomodoro = PomodoroConfig()
    private var isPomodoro = false
    private var phase = TimerSession.focus
    /// The focus session of the cycle that is on, or that the current break follows. From 1.
    public private(set) var focusNumber = 1
    public private(set) var status = TimerStatus.idle
    /// When the timer that is under way was started. Nil when idle.
    public private(set) var startedAt: Date?
    /// The session that ran out last, until something else is done.
    public private(set) var lastFinish: TimerSession?

    /// Date arithmetic is off by fractions of a microsecond, which must not round up to a second.
    private static let tolerance = 0.001

    public init() {}

    public var mode: TimerMode {
        isPomodoro ? .pomodoro(pomodoro) : .countdown(seconds: countdownSeconds)
    }

    public var session: TimerSession {
        isPomodoro ? phase : .countdown
    }

    /// The full length of the current session, in seconds.
    public var length: Int {
        switch session {
        case .countdown: countdownSeconds
        case .focus: pomodoro.focusSeconds
        case .shortBreak: pomodoro.shortBreakSeconds
        case .longBreak: pomodoro.longBreakSeconds
        }
    }

    /// A finish is waited for only while running, and App Nap must not delay that wait.
    public var holdsOffAppNap: Bool {
        if case .running = status { true } else { false }
    }

    public var completedFocusCount: Int {
        phase == .focus ? focusNumber - 1 : focusNumber
    }

    public func remaining(now: Date) -> TimeInterval {
        switch status {
        case .idle: TimeInterval(length)
        case .paused(let remaining): remaining
        case .running(let end): min(TimeInterval(length), max(0, end.timeIntervalSince(now)))
        }
    }

    /// Rounded up, so that the last second shows until the end.
    public func wholeSeconds(now: Date) -> Int {
        max(0, Int((remaining(now: now) - Self.tolerance).rounded(.up)))
    }

    /// Only while idle: a timer under way is never thrown away by a change of mode.
    public mutating func select(_ mode: TimerMode) {
        guard status == .idle else { return }
        switch mode {
        case .countdown(let seconds):
            isPomodoro = false
            countdownSeconds = seconds
        case .pomodoro(let config):
            isPomodoro = true
            pomodoro = config
            focusNumber = min(focusNumber, config.sessionsBeforeLongBreak)
        }
        lastFinish = nil
    }

    public mutating func setCountdown(minutes: Int) {
        let range = Self.countdownMinutes
        select(.countdown(seconds: min(max(minutes, range.lowerBound), range.upperBound) * 60))
    }

    public mutating func start(now: Date) {
        guard status == .idle else { return }
        status = .running(end: now.addingTimeInterval(TimeInterval(length)))
        startedAt = now
        lastFinish = nil
    }

    public mutating func pause(now: Date) {
        guard case .running = status else { return }
        let left = remaining(now: now)
        guard left > Self.tolerance else { return }
        status = .paused(remaining: left)
    }

    public mutating func resume(now: Date) {
        guard case .paused(let left) = status else { return }
        status = .running(end: now.addingTimeInterval(left))
    }

    /// Back to the start of the current session.
    public mutating func reset() {
        status = .idle
        startedAt = nil
        lastFinish = nil
    }

    /// Prepares the next Pomodoro session, without an event.
    public mutating func skip() {
        guard isPomodoro else { return }
        advance()
        reset()
    }

    /// Returns each finish once, however late it is called. The next session does not start by itself.
    public mutating func tick(now: Date) -> [TimerEvent] {
        guard case .running(let end) = status else { return [] }
        let left = end.timeIntervalSince(now)
        guard left <= Self.tolerance else {
            // The clock was set back: count the full length from here, rather than stand still.
            if left > TimeInterval(length) + Self.tolerance {
                status = .running(end: now.addingTimeInterval(TimeInterval(length)))
            }
            return []
        }
        let event = TimerEvent.finished(session, seconds: length)
        let finished = session
        if isPomodoro { advance() }
        reset()
        lastFinish = finished
        return [event]
    }

    private mutating func advance() {
        switch phase {
        case .focus:
            phase = focusNumber >= pomodoro.sessionsBeforeLongBreak ? .longBreak : .shortBreak
        case .longBreak:
            phase = .focus
            focusNumber = 1
        case .shortBreak, .countdown:
            phase = .focus
            focusNumber += 1
        }
    }

    /// False for saved data that decodes and yet cannot be a timer.
    var isValid: Bool {
        let day = 1...86_400
        guard day.contains(countdownSeconds), day.contains(pomodoro.focusSeconds),
            day.contains(pomodoro.shortBreakSeconds), day.contains(pomodoro.longBreakSeconds),
            (1...12).contains(pomodoro.sessionsBeforeLongBreak),
            (1...pomodoro.sessionsBeforeLongBreak).contains(focusNumber), phase != .countdown
        else { return false }
        // The pill is ordered by when the timer under way was started.
        guard status == .idle || startedAt != nil else { return false }
        if case .paused(let left) = status { return left > 0 && left <= TimeInterval(length) }
        return true
    }
}
