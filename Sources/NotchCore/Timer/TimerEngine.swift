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
    case stopwatch
}

/// What Pomodoro lets the user change, each a whole number: minutes, but for the sessions, a count.
public enum PomodoroSetting: CaseIterable, Sendable {
    case focus, shortBreak, longBreak, sessions, dailyGoal

    public var range: ClosedRange<Int> {
        switch self {
        case .focus: 5...120
        case .shortBreak: 1...60
        case .longBreak: 1...120
        case .sessions: 1...12
        case .dailyGoal: 0...720
        }
    }

    /// The value one step up or down, or nil when there is none. Lengths move to the next multiple
    /// of 5 minutes, and by one below 5; the goal to the next multiple of 30. A value between two
    /// steps, as the ruler gives, goes to the nearer one in that direction.
    public func next(after value: Int, up: Bool) -> Int? {
        let next: Int
        switch self {
        case .sessions: next = value + (up ? 1 : -1)
        case .dailyGoal: next = Self.multiple(of: 30, after: value, up: up)
        case .focus, .shortBreak, .longBreak:
            next = up && value < 5 || !up && value <= 5
                ? value + (up ? 1 : -1) : Self.multiple(of: 5, after: value, up: up)
        }
        let held = min(max(next, range.lowerBound), range.upperBound)
        // Held at an end that it was already at or past: there is no such step.
        return (up ? held > value : held < value) ? held : nil
    }

    private static func multiple(of step: Int, after value: Int, up: Bool) -> Int {
        up ? (value / step + 1) * step : (value - 1) / step * step
    }
}

/// What is being timed.
public enum TimerSession: String, Codable, Sendable {
    case countdown, focus, shortBreak, longBreak, stopwatch
}

public enum TimerStatus: Codable, Equatable, Sendable {
    /// Ready, at the full length of the session.
    case idle
    /// An end date and not a counter, so that sleep needs no special handling.
    case running(end: Date)
    case paused(remaining: TimeInterval)
    /// The stopwatch counting up from a date, which moves forward by the time it spent held.
    case counting(since: Date)
    /// The stopwatch held at this much.
    case held(elapsed: TimeInterval)
}

public enum TimerEvent: Equatable, Sendable {
    case finished(TimerSession, seconds: Int)
}

/// A focus session that ran out.
struct FocusRecord: Codable, Equatable, Sendable {
    var end: Date
    var seconds: Int
}

/// A countdown, a Pomodoro cycle or a stopwatch, one at a time. It never reads the time: every call
/// that needs it is given it.
public struct TimerEngine: Codable, Equatable, Sendable {
    public static let countdownMinutes = 1...180
    /// 99:59:59, the most the stopwatch shows.
    public static let stopwatchLimit: TimeInterval = 359_999

    /// Kept while Pomodoro is chosen, as the cycle is kept while the countdown is.
    public private(set) var countdownSeconds = 25 * 60
    public private(set) var pomodoro = PomodoroConfig()
    private var isPomodoro = false
    private var mcpFocusSeconds: Int?
    /// Focus, or one of the breaks. Which break is shown depends on the place and the count.
    private var phase = TimerSession.focus
    /// The focus session the cycle has reached. From 1, and kept when the count is lowered below
    /// it, so that raising the count again changes nothing.
    private var cyclePlace = 1
    public private(set) var status = TimerStatus.idle
    /// When the timer that is under way was started. Nil when idle.
    public private(set) var startedAt: Date?
    /// The session that ran out last, until something else is done.
    public private(set) var lastFinish: TimerSession?
    private var isStopwatch = false
    /// Minutes of focus aimed at each day. None at 0.
    public private(set) var dailyGoalMinutes = 120
    /// The last two days of focus sessions, enough for any "today".
    private var focusLog: [FocusRecord] = []

    /// Date arithmetic is off by fractions of a microsecond, which must not round up to a second.
    private static let tolerance = 0.001

    public init() {}

    public var mode: TimerMode {
        if isStopwatch { return .stopwatch }
        return isPomodoro ? .pomodoro(pomodoro) : .countdown(seconds: countdownSeconds)
    }

    public var session: TimerSession {
        if isStopwatch { return .stopwatch }
        guard isPomodoro else { return .countdown }
        if phase == .focus { return .focus }
        return cyclePlace >= pomodoro.sessionsBeforeLongBreak ? .longBreak : .shortBreak
    }

    /// The focus session of the cycle that is on, or that the current break follows. From 1.
    public var focusNumber: Int {
        min(cyclePlace, pomodoro.sessionsBeforeLongBreak)
    }

    /// The full length of the current session, in seconds. The stopwatch has none, and gives 0.
    public var length: Int {
        switch session {
        case .countdown: countdownSeconds
        case .focus: mcpFocusSeconds ?? pomodoro.focusSeconds
        case .shortBreak: pomodoro.shortBreakSeconds
        case .longBreak: pomodoro.longBreakSeconds
        case .stopwatch: 0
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
        case .counting, .held: 0
        }
    }

    /// What the stopwatch shows: never below zero, whatever the clock does, and held at its limit.
    public func elapsed(now: Date) -> TimeInterval {
        let elapsed =
            switch status {
            case .counting(let since): now.timeIntervalSince(since)
            case .held(let elapsed): elapsed
            case .idle, .running, .paused: 0.0
            }
        return min(max(0, elapsed), Self.stopwatchLimit)
    }

    /// The number on show. A countdown is rounded up, so that the last second shows until the end;
    /// the stopwatch down, so that a second shows once it has passed.
    public func wholeSeconds(now: Date) -> Int {
        if isStopwatch { return Int((elapsed(now: now) + Self.tolerance).rounded(.down)) }
        return max(0, Int((remaining(now: now) - Self.tolerance).rounded(.up)))
    }

    /// Only while idle: a timer under way is never thrown away by a change of mode.
    public mutating func select(_ mode: TimerMode) {
        guard status == .idle else { return }
        switch mode {
        case .countdown(let seconds):
            isPomodoro = false
            isStopwatch = false
            countdownSeconds = seconds
        case .pomodoro(let config):
            isPomodoro = true
            isStopwatch = false
            pomodoro = config
        case .stopwatch:
            isPomodoro = false
            isStopwatch = true
        }
        lastFinish = nil
    }

    public mutating func setCountdown(minutes: Int) {
        let range = Self.countdownMinutes
        select(.countdown(seconds: min(max(minutes, range.lowerBound), range.upperBound) * 60))
    }

    /// Sets the length of what comes next, in the mode that is chosen, within its own limits.
    public mutating func setLength(minutes: Int) {
        guard status == .idle, let limits = lengthLimits else { return }
        let held = min(max(minutes, limits.lowerBound), limits.upperBound)
        switch session {
        case .countdown: setCountdown(minutes: held)
        case .focus: set(.focus, to: held)
        case .shortBreak: set(.shortBreak, to: held)
        case .longBreak: set(.longBreak, to: held)
        case .stopwatch: break
        }
    }

    /// The minutes the current session can be set to. None for the stopwatch.
    public var lengthLimits: ClosedRange<Int>? {
        switch session {
        case .countdown: Self.countdownMinutes
        case .focus: PomodoroSetting.focus.range
        case .shortBreak: PomodoroSetting.shortBreak.range
        case .longBreak: PomodoroSetting.longBreak.range
        case .stopwatch: nil
        }
    }

    public func value(of setting: PomodoroSetting) -> Int {
        switch setting {
        case .focus: pomodoro.focusSeconds / 60
        case .shortBreak: pomodoro.shortBreakSeconds / 60
        case .longBreak: pomodoro.longBreakSeconds / 60
        case .sessions: pomodoro.sessionsBeforeLongBreak
        case .dailyGoal: dailyGoalMinutes
        }
    }

    /// One click on − or +. Nothing while a timer is under way, or past an end.
    public mutating func step(_ setting: PomodoroSetting, up: Bool) {
        guard status == .idle, let next = setting.next(after: value(of: setting), up: up) else { return }
        set(setting, to: next)
    }

    private mutating func set(_ setting: PomodoroSetting, to value: Int) {
        guard setting != .dailyGoal else {
            dailyGoalMinutes = value
            return
        }
        var config = pomodoro
        switch setting {
        case .focus: config.focusSeconds = value * 60
        case .shortBreak: config.shortBreakSeconds = value * 60
        case .longBreak: config.longBreakSeconds = value * 60
        case .sessions: config.sessionsBeforeLongBreak = value
        case .dailyGoal: break
        }
        select(.pomodoro(config))
    }

    /// The focus sessions that ran out on the day of `now`.
    public func focusToday(now: Date, calendar: Calendar) -> (seconds: Int, sessions: Int) {
        let today = focusLog.filter { calendar.isDate($0.end, inSameDayAs: now) }
        return (today.reduce(0) { $0 + $1.seconds }, today.count)
    }

    public mutating func startMCPFocus(minutes: Int, now: Date) throws -> Date {
        guard PomodoroSetting.focus.range.contains(minutes) else { throw MCPFailure.invalidInput }
        guard status == .idle else { throw MCPFailure.timerBusy }
        var next = self
        next.select(.pomodoro(pomodoro))
        guard next.session == .focus else { throw MCPFailure.timerBusy }
        next.mcpFocusSeconds = minutes * 60
        next.start(now: now)
        guard case .running(let end) = next.status else { throw MCPFailure.timerBusy }
        self = next
        return end
    }

    public mutating func stopMCPFocus() -> Bool {
        guard mcpFocusSeconds != nil, session == .focus else { return false }
        switch status {
        case .running, .paused:
            reset()
            return true
        case .idle, .counting, .held:
            return false
        }
    }

    public mutating func start(now: Date) {
        guard status == .idle else { return }
        // What is shown is now what is being done.
        if isPomodoro {
            phase = session
            cyclePlace = focusNumber
        }
        status = isStopwatch ? .counting(since: now) : .running(end: now.addingTimeInterval(TimeInterval(length)))
        startedAt = now
        lastFinish = nil
    }

    public mutating func pause(now: Date) {
        if case .counting(let since) = status {
            // Kept beyond the limit: that holds only what is shown.
            status = .held(elapsed: max(0, now.timeIntervalSince(since)))
            return
        }
        guard case .running = status else { return }
        let left = remaining(now: now)
        guard left > Self.tolerance else { return }
        status = .paused(remaining: left)
    }

    public mutating func resume(now: Date) {
        if case .held(let elapsed) = status {
            status = .counting(since: now.addingTimeInterval(-elapsed))
            return
        }
        guard case .paused(let left) = status else { return }
        status = .running(end: now.addingTimeInterval(left))
    }

    /// Back to the start of the current session.
    public mutating func reset() {
        mcpFocusSeconds = nil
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
        // The clock was set back to before the stopwatch began: count from here.
        if case .counting(let since) = status, since > now { status = .counting(since: now) }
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
        if finished == .focus { record(FocusRecord(end: end, seconds: length)) }
        if isPomodoro { advance() }
        reset()
        lastFinish = finished
        return [event]
    }

    private mutating func record(_ session: FocusRecord) {
        focusLog.removeAll { session.end.timeIntervalSince($0.end) > 2 * 86_400 }
        focusLog.append(session)
    }

    /// On from what is shown.
    private mutating func advance() {
        switch session {
        case .focus:
            phase = .shortBreak
            cyclePlace = focusNumber
        case .longBreak:
            phase = .focus
            cyclePlace = 1
        case .shortBreak, .countdown, .stopwatch:
            phase = .focus
            cyclePlace = focusNumber + 1
        }
    }

    /// False for saved data that decodes and yet cannot be a timer.
    var isValid: Bool {
        let day = 1...86_400
        guard day.contains(countdownSeconds), day.contains(pomodoro.focusSeconds),
            day.contains(pomodoro.shortBreakSeconds), day.contains(pomodoro.longBreakSeconds),
            (1...12).contains(pomodoro.sessionsBeforeLongBreak),
            PomodoroSetting.sessions.range.contains(cyclePlace),
            // Only an idle cycle may stand beyond its count: starting brings it within.
            !isPomodoro || status == .idle || cyclePlace <= pomodoro.sessionsBeforeLongBreak,
            phase != .countdown, phase != .stopwatch, !(isPomodoro && isStopwatch),
            PomodoroSetting.dailyGoal.range.contains(dailyGoalMinutes),
            focusLog.allSatisfy({ day.contains($0.seconds) })
        else { return false }
        if let seconds = mcpFocusSeconds {
            guard session == .focus, status != .idle, seconds.isMultiple(of: 60),
                PomodoroSetting.focus.range.contains(seconds / 60)
            else { return false }
        }
        // The pill is ordered by when the timer under way was started.
        guard status == .idle || startedAt != nil else { return false }
        switch status {
        case .idle: return true
        case .running: return !isStopwatch
        case .paused(let left): return !isStopwatch && left > 0 && left <= TimeInterval(length)
        case .counting: return isStopwatch
        case .held(let elapsed): return isStopwatch && elapsed >= 0
        }
    }
}

extension TimerEngine {
    private enum CodingKeys: String, CodingKey {
        case countdownSeconds, pomodoro, isPomodoro, phase, status, startedAt, lastFinish
        case isStopwatch, dailyGoalMinutes, focusLog, mcpFocusSeconds
        case cyclePlace = "focusNumber"
    }

    /// A timer saved by an earlier version has none of what was added since, and keeps the defaults.
    /// What it did have is required, as before.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        countdownSeconds = try values.decode(Int.self, forKey: .countdownSeconds)
        pomodoro = try values.decode(PomodoroConfig.self, forKey: .pomodoro)
        mcpFocusSeconds = try values.decodeIfPresent(Int.self, forKey: .mcpFocusSeconds)
        isPomodoro = try values.decode(Bool.self, forKey: .isPomodoro)
        phase = try values.decode(TimerSession.self, forKey: .phase)
        cyclePlace = try values.decode(Int.self, forKey: .cyclePlace)
        status = try values.decode(TimerStatus.self, forKey: .status)
        startedAt = try values.decodeIfPresent(Date.self, forKey: .startedAt)
        lastFinish = try values.decodeIfPresent(TimerSession.self, forKey: .lastFinish)
        isStopwatch = try values.decodeIfPresent(Bool.self, forKey: .isStopwatch) ?? false
        dailyGoalMinutes = try values.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes) ?? dailyGoalMinutes
        focusLog = try values.decodeIfPresent([FocusRecord].self, forKey: .focusLog) ?? []
    }
}
