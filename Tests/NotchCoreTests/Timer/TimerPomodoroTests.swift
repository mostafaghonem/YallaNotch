import Foundation
import Testing
@testable import NotchCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Africa/Cairo")!
    return calendar
}()

private func time(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func pomodoro() -> TimerEngine {
    var engine = TimerEngine()
    engine.select(.pomodoro(PomodoroConfig()))
    return engine
}

private func today(_ engine: TimerEngine, _ now: Date) -> [Int] {
    let focus = engine.focusToday(now: now, calendar: calendar)
    return [focus.seconds / 60, focus.sessions]
}

/// Runs the current session to its end.
private func run(_ engine: inout TimerEngine, from start: Date) {
    engine.start(now: start)
    _ = engine.tick(now: start + TimeInterval(engine.length))
}

struct TimerPomodoroTests {
    @Test(arguments: [
        (PomodoroSetting.focus, 25, 30, 20), (.focus, 5, 10, nil), (.focus, 120, nil, 115), (.focus, 27, 30, 25),
        (.shortBreak, 5, 10, 4), (.shortBreak, 4, 5, 3), (.shortBreak, 1, 2, nil), (.shortBreak, 60, nil, 55),
        (.shortBreak, 7, 10, 5), (.longBreak, 15, 20, 10), (.longBreak, 120, nil, 115),
        (.sessions, 4, 5, 3), (.sessions, 1, 2, nil), (.sessions, 12, nil, 11),
        (.dailyGoal, 120, 150, 90), (.dailyGoal, 0, 30, nil), (.dailyGoal, 720, nil, 690), (.dailyGoal, 45, 60, 30),
    ] as [(PomodoroSetting, Int, Int?, Int?)])
    func stepsUpAndDown(_ setting: PomodoroSetting, _ value: Int, _ up: Int?, _ down: Int?) {
        #expect(setting.next(after: value, up: true) == up)
        #expect(setting.next(after: value, up: false) == down)
    }

    /// An earlier version accepted longer lengths.
    @Test func aValueOutsideTheRangeComesBackIntoIt() {
        #expect(PomodoroSetting.focus.next(after: 200, up: false) == 120)
        #expect(PomodoroSetting.focus.next(after: 200, up: true) == nil)
        #expect(PomodoroSetting.focus.next(after: 1, up: false) == nil)
        #expect(PomodoroSetting.focus.next(after: 1, up: true) == 5)
    }

    @Test func stepsChangeTheLengthsWhileIdleOnly() {
        var engine = pomodoro()
        for setting in PomodoroSetting.allCases { engine.step(setting, up: true) }
        #expect(PomodoroSetting.allCases.map { engine.value(of: $0) } == [30, 10, 20, 5, 150])
        #expect(engine.pomodoro.focusSeconds == 1800)
        engine.start(now: time(1, 9))
        let running = engine
        for setting in PomodoroSetting.allCases { engine.step(setting, up: false) }
        engine.setLength(minutes: 1)
        #expect(engine == running)
    }

    @Test func theLengthOfTheCurrentSessionCanBeSetWithinItsOwnLimits() {
        var engine = pomodoro()
        engine.setLength(minutes: 180)
        #expect(engine.length == 120 * 60)
        #expect(engine.mode == .pomodoro(engine.pomodoro), "and it stays Pomodoro")
        engine.setLength(minutes: 1)
        #expect(engine.length == 5 * 60)
        engine.skip()
        engine.setLength(minutes: 90)
        #expect(engine.pomodoro.shortBreakSeconds == 60 * 60)
        #expect(engine.pomodoro.focusSeconds == 5 * 60)
        var countdown = TimerEngine()
        countdown.setLength(minutes: 90)
        #expect(countdown.length == 90 * 60)
    }

    /// A cycle of 4, `skipped` sessions in: focus 1, its break, and so on to the long break.
    private func cycle(_ skipped: Int) -> TimerEngine {
        var engine = pomodoro()
        for _ in 0..<skipped { engine.skip() }
        return engine
    }

    private func setSessions(_ engine: inout TimerEngine, to count: Int) {
        while engine.value(of: .sessions) != count {
            engine.step(.sessions, up: engine.value(of: .sessions) < count)
        }
    }

    /// Saved and read again.
    private func reloaded(_ engine: TimerEngine) throws -> TimerEngine {
        let copy = try JSONDecoder().decode(TimerEngine.self, from: JSONEncoder().encode(engine))
        #expect(copy.isValid)
        return copy
    }

    @Test(arguments: 0..<8, [1, 2, 3, 12])
    func changingTheNumberOfSessionsAndBackChangesNothing(_ skipped: Int, _ other: Int) throws {
        var engine = cycle(skipped)
        let before = engine
        setSessions(&engine, to: other)
        #expect(engine.isValid)
        #expect(engine.focusNumber <= other)
        #expect(engine.completedFocusCount <= other)
        engine = try reloaded(engine)
        setSessions(&engine, to: 4)
        #expect(engine == before)
    }

    @Test func theShownPlaceFollowsTheCount() {
        var engine = cycle(5)
        #expect(engine.session == .shortBreak)
        #expect(engine.focusNumber == 3)
        setSessions(&engine, to: 3)
        #expect(engine.session == .longBreak)
        #expect(engine.length == 15 * 60)
        setSessions(&engine, to: 2)
        #expect(engine.session == .longBreak)
        #expect(engine.focusNumber == 2)
        setSessions(&engine, to: 6)
        #expect(engine.session == .shortBreak)
        #expect(engine.focusNumber == 3)
    }

    @Test(arguments: 0..<8, 1...4)
    func skippingGoesOnFromWhatIsShown(_ skipped: Int, _ sessions: Int) throws {
        var engine = cycle(skipped)
        setSessions(&engine, to: sessions)
        let shown = (engine.session, engine.focusNumber)
        engine.skip()
        switch shown.0 {
        case .focus: #expect(engine.focusNumber == shown.1)
        case .shortBreak: #expect(engine.focusNumber == shown.1 + 1)
        default: #expect(engine.focusNumber == 1)
        }
        for _ in 0..<12 {
            engine = try reloaded(engine)
            engine.skip()
        }
    }

    @Test(arguments: 0..<8)
    func startingMakesTheShownPlaceTheRealOne(_ skipped: Int) throws {
        var engine = cycle(skipped)
        let wasFocus = engine.session == .focus
        setSessions(&engine, to: 1)
        engine.start(now: time(1, 9))
        #expect(try reloaded(engine) == engine)
        engine.reset()
        setSessions(&engine, to: 4)
        #expect(engine.focusNumber == 1)
        #expect(engine.session == (wasFocus ? .focus : .shortBreak))
    }

    @Test func aCountdownLeavesTheCycleAlone() throws {
        var engine = cycle(5)
        let before = engine
        setSessions(&engine, to: 1)
        engine.select(.countdown(seconds: 1500))
        engine.start(now: time(1, 9))
        engine = try reloaded(engine)
        engine.reset()
        engine.select(.pomodoro(engine.pomodoro))
        setSessions(&engine, to: 4)
        #expect(engine == before)
    }

    @Test func countsTheFocusThatRanOutToday() {
        var engine = pomodoro()
        #expect(today(engine, time(1, 9)) == [0, 0])
        run(&engine, from: time(1, 9))
        #expect(today(engine, time(1, 10)) == [25, 1])
        run(&engine, from: time(1, 10))
        #expect(today(engine, time(1, 11)) == [25, 1], "a break is not focus")
        run(&engine, from: time(1, 11))
        #expect(today(engine, time(1, 23, 59)) == [50, 2])
        #expect(today(engine, time(2, 0)) == [0, 0], "a new day starts at zero")
    }

    @Test func aSkippedOrResetSessionDoesNotCount() {
        var engine = pomodoro()
        engine.start(now: time(1, 9))
        engine.reset()
        engine.start(now: time(1, 9))
        engine.skip()
        var countdown = TimerEngine()
        run(&countdown, from: time(1, 9))
        #expect(today(engine, time(1, 10)) == [0, 0])
        #expect(today(countdown, time(1, 10)) == [0, 0])
    }

    @Test func aSessionCountsOnTheDayItEndsHoweverLateThatIsNoticed() {
        var engine = pomodoro()
        engine.start(now: time(1, 23, 45))
        _ = engine.tick(now: time(3, 8))
        #expect(today(engine, time(2, 9)) == [25, 1])
        #expect(today(engine, time(3, 8)) == [0, 0])

        var before = pomodoro()
        before.start(now: time(1, 23))
        _ = before.tick(now: time(2, 8))
        #expect(today(before, time(2, 8)) == [0, 0])
        #expect(today(before, time(1, 23, 59)) == [25, 1])
    }

    @Test func oldDaysAreNotKeptForEver() {
        var engine = pomodoro()
        for day in 1...20 {
            run(&engine, from: time(day, 9))
            engine.skip()
        }
        #expect(today(engine, time(20, 12)) == [25, 1])
        #expect(today(engine, time(10, 12)) == [0, 0])
    }

    @Test func theGoalIsKeptInEveryMode() {
        var engine = pomodoro()
        #expect(engine.dailyGoalMinutes == 120)
        engine.step(.dailyGoal, up: true)
        engine.select(.stopwatch)
        engine.select(.countdown(seconds: 60))
        #expect(engine.dailyGoalMinutes == 150)
    }
}
