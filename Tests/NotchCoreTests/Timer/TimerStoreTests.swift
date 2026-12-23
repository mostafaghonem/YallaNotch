import Foundation
import Testing
@testable import NotchCore

private let t0 = Date(timeIntervalSinceReferenceDate: 819_800_000.3)

struct TimerStoreTests {
    /// Empty defaults in a temporary file, never the user's preferences.
    private func withStore(_ body: (TimerStore, UserDefaults) throws -> Void) throws {
        let suite = FileManager.default.temporaryDirectory
            .appendingPathComponent("notch-tests-\(UUID().uuidString)").path
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(atPath: suite + ".plist")
        }
        try body(TimerStore(defaults: defaults), defaults)
    }

    private func running(_ seconds: Int) -> TimerEngine {
        var engine = TimerEngine()
        engine.select(.countdown(seconds: seconds))
        engine.start(now: t0)
        return engine
    }

    @Test func nothingSavedGivesAFreshTimerAndWritesNothing() throws {
        try withStore { store, defaults in
            #expect(store.restore(now: t0) == TimerEngine())
            #expect(defaults.object(forKey: TimerStore.key) == nil)
        }
    }

    @Test func aRunningTimerIsRestored() throws {
        try withStore { store, _ in
            store.save(running(600))
            let engine = store.restore(now: t0 + 100)
            #expect(engine.wholeSeconds(now: t0 + 100) == 500)
            #expect(engine == running(600))
        }
    }

    @Test func aPausedTimerIsRestored() throws {
        try withStore { store, _ in
            var engine = running(600)
            engine.pause(now: t0 + 60)
            store.save(engine)
            #expect(store.restore(now: t0 + 86_400) == engine)
        }
    }

    @Test func aTimerThatEndedWhileClosedIsShownAsFinishedAndDoesNotFinishAgain() throws {
        try withStore { store, _ in
            store.save(running(600))
            var engine = store.restore(now: t0 + 86_400)
            #expect(engine.status == .idle)
            #expect(engine.lastFinish == .countdown)
            #expect(engine.tick(now: t0 + 86_500) == [])
            #expect(store.restore(now: t0 + 90_000) == engine, "and it is saved that way")
        }
    }

    @Test(arguments: [
        "not json",
        "{}",
        #"{"isPomodoro":false}"#,
    ])
    func damagedDataGivesAFreshTimer(_ text: String) throws {
        try withStore { store, defaults in
            defaults.set(Data(text.utf8), forKey: TimerStore.key)
            #expect(store.restore(now: t0) == TimerEngine())
        }
    }

    @Test func anotherTypeUnderTheKeyGivesAFreshTimer() throws {
        try withStore { store, defaults in
            defaults.set("running", forKey: TimerStore.key)
            #expect(store.restore(now: t0) == TimerEngine())
        }
    }

    @Test func aTimerUnderWayWithoutAStartIsNotOne() throws {
        try withStore { store, defaults in
            let good = try JSONEncoder().encode(running(600))
            var object = try #require(try JSONSerialization.jsonObject(with: good) as? [String: Any])
            object["startedAt"] = nil
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: TimerStore.key)
            #expect(store.restore(now: t0) == TimerEngine())
        }
    }

    /// Readable, but not a state the timer can be in.
    @Test(arguments: [
        ("countdownSeconds", "0"), ("countdownSeconds", "-5"), ("countdownSeconds", "999999999"),
        ("focusNumber", "0"), ("focusNumber", "13"), ("status", #"{"paused":{"remaining":-1}}"#),
        ("status", #"{"paused":{"remaining":999999}}"#),
        ("pomodoro", #"{"focusSeconds":0,"shortBreakSeconds":300,"longBreakSeconds":900,"sessionsBeforeLongBreak":4}"#),
        ("pomodoro", #"{"focusSeconds":60,"shortBreakSeconds":60,"longBreakSeconds":60,"sessionsBeforeLongBreak":0}"#),
    ])
    func impossibleValuesGiveAFreshTimer(_ field: String, _ json: String) throws {
        try withStore { store, defaults in
            let good = try JSONEncoder().encode(running(600))
            var object = try #require(try JSONSerialization.jsonObject(with: good) as? [String: Any])
            object[field] = try JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: TimerStore.key)
            #expect(store.restore(now: t0) == TimerEngine())
        }
    }

    /// Under way, a Pomodoro is always within its cycle.
    @Test func aRunningPomodoroBeyondItsCycleIsNotOne() throws {
        try withStore { store, defaults in
            var engine = TimerEngine()
            engine.select(.pomodoro(PomodoroConfig()))
            engine.start(now: t0)
            var object = try #require(
                try JSONSerialization.jsonObject(with: try JSONEncoder().encode(engine)) as? [String: Any])
            object["focusNumber"] = 5
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: TimerStore.key)
            #expect(store.restore(now: t0) == TimerEngine())
        }
    }

    // MARK: Saved by the version before

    private func restored(_ json: String, at now: Date) throws -> TimerEngine {
        var engine = TimerEngine()
        try withStore { store, defaults in
            defaults.set(Data(json.utf8), forKey: TimerStore.key)
            engine = store.restore(now: now)
        }
        return engine
    }

    private let changed = PomodoroConfig(
        focusSeconds: 3000, shortBreakSeconds: 600, longBreakSeconds: 1800, sessionsBeforeLongBreak: 3)

    @Test func anIdleCountdownSavedBefore() throws {
        let engine = try restored(Saved.countdownIdle, at: t0 + 30)
        #expect(engine.mode == .countdown(seconds: 600))
        #expect(engine.status == .idle)
        #expect(engine.pomodoro == PomodoroConfig())
        #expect(engine.startedAt == nil)
        #expect(engine.dailyGoalMinutes == 120)
    }

    @Test func aRunningCountdownSavedBefore() throws {
        let engine = try restored(Saved.countdownRunning, at: t0 + 100)
        #expect(engine.mode == .countdown(seconds: 600))
        #expect(engine.status == .running(end: t0 + 600))
        #expect(engine.startedAt == t0)
    }

    @Test func aPausedCountdownSavedBefore() throws {
        let engine = try restored(Saved.countdownPaused, at: t0 + 86_400)
        #expect(engine.status == .paused(remaining: 540))
        #expect(engine.startedAt == t0)
    }

    @Test func aFinishedCountdownSavedBefore() throws {
        let engine = try restored(Saved.countdownFinished, at: t0 + 86_400)
        #expect(engine.status == .idle)
        #expect(engine.lastFinish == .countdown)
    }

    @Test func anIdlePomodoroSavedBefore() throws {
        let engine = try restored(Saved.pomodoroIdle, at: t0)
        #expect(engine.mode == .pomodoro(changed))
        #expect(engine.session == .shortBreak)
        #expect(engine.focusNumber == 1)
        #expect(engine.status == .idle)
        #expect(engine.countdownSeconds == 1500)
    }

    @Test func aRunningPomodoroSavedBefore() throws {
        let engine = try restored(Saved.pomodoroRunning, at: t0 + 100)
        #expect(engine.mode == .pomodoro(changed))
        #expect(engine.session == .shortBreak)
        #expect(engine.status == .running(end: t0 + 600))
    }

    @Test func aPausedPomodoroSavedBefore() throws {
        let engine = try restored(Saved.pomodoroPaused, at: t0 + 100)
        #expect(engine.mode == .pomodoro(changed))
        #expect(engine.status == .paused(remaining: 540))
    }

    @Test func aFinishedPomodoroSavedBefore() throws {
        let engine = try restored(Saved.pomodoroFinished, at: t0)
        #expect(engine.mode == .pomodoro(changed))
        #expect(engine.session == .focus)
        #expect(engine.focusNumber == 2)
        #expect(engine.lastFinish == .shortBreak)
    }

    /// A focus that ran out while the app was closed counts, on the day it ended.
    @Test func aFocusSavedBeforeThatEndedWhileClosedCountsToday() throws {
        let engine = try restored(Saved.focusRunning, at: t0 + 3100)
        #expect(engine.lastFinish == .focus)
        #expect(engine.session == .shortBreak)
        let focus = engine.focusToday(now: t0 + 3000, calendar: Calendar(identifier: .gregorian))
        #expect(focus.seconds == 3000)
        #expect(focus.sessions == 1)
    }

    // MARK: Saved by this version

    @Test func lengthsGoalAndTodaySurviveARestart() throws {
        try withStore { store, _ in
            var engine = TimerEngine()
            engine.select(.pomodoro(changed))
            engine.step(.dailyGoal, up: true)
            engine.start(now: t0)
            _ = engine.tick(now: t0 + 3000)
            store.save(engine)
            #expect(store.restore(now: t0 + 4000) == engine)
        }
    }

    @Test func aStopwatchIsRestoredRunningOrHeld() throws {
        try withStore { store, _ in
            var engine = TimerEngine()
            engine.select(.stopwatch)
            store.save(engine)
            #expect(store.restore(now: t0) == engine)
            engine.start(now: t0)
            store.save(engine)
            #expect(store.restore(now: t0 + 86_400).wholeSeconds(now: t0 + 86_400) == 86_400)
            engine.pause(now: t0 + 500_000)
            store.save(engine)
            #expect(store.restore(now: t0 + 600_000) == engine)
        }
    }

    @Test(arguments: [
        ("isPomodoro", "true"), ("phase", #""stopwatch""#), ("status", #"{"running":{"end":1}}"#),
        ("status", #"{"paused":{"remaining":10}}"#), ("status", #"{"held":{"elapsed":-1}}"#),
        ("dailyGoalMinutes", "-30"), ("dailyGoalMinutes", "100000"), ("focusLog", #"[{"end":1,"seconds":0}]"#),
    ])
    func impossibleStopwatchesGiveAFreshTimer(_ field: String, _ json: String) throws {
        try withStore { store, defaults in
            var engine = TimerEngine()
            engine.select(.stopwatch)
            engine.start(now: t0)
            var object = try #require(
                try JSONSerialization.jsonObject(with: try JSONEncoder().encode(engine)) as? [String: Any])
            object[field] = try JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: TimerStore.key)
            #expect(store.restore(now: t0) == TimerEngine())
        }
    }
}

/// What `TimerStore` wrote before the stopwatch and the goal, taken from that version.
private enum Saved {
    static let countdownIdle = #"{"phase":"focus","pomodoro":{"shortBreakSeconds":300,"longBreakSeconds":900,"sessionsBeforeLongBreak":4,"focusSeconds":1500},"isPomodoro":false,"status":{"idle":{}},"countdownSeconds":600,"focusNumber":1}"#
    static let countdownRunning = #"{"status":{"running":{"end":819800600.3}},"pomodoro":{"shortBreakSeconds":300,"longBreakSeconds":900,"sessionsBeforeLongBreak":4,"focusSeconds":1500},"focusNumber":1,"isPomodoro":false,"countdownSeconds":600,"startedAt":819800000.3,"phase":"focus"}"#
    static let countdownPaused = #"{"status":{"paused":{"remaining":540}},"pomodoro":{"shortBreakSeconds":300,"longBreakSeconds":900,"sessionsBeforeLongBreak":4,"focusSeconds":1500},"focusNumber":1,"isPomodoro":false,"countdownSeconds":600,"startedAt":819800000.3,"phase":"focus"}"#
    static let countdownFinished = #"{"phase":"focus","countdownSeconds":600,"lastFinish":"countdown","focusNumber":1,"status":{"idle":{}},"pomodoro":{"shortBreakSeconds":300,"longBreakSeconds":900,"focusSeconds":1500,"sessionsBeforeLongBreak":4},"isPomodoro":false}"#
    static let pomodoroIdle = #"{"isPomodoro":true,"pomodoro":{"shortBreakSeconds":600,"focusSeconds":3000,"longBreakSeconds":1800,"sessionsBeforeLongBreak":3},"focusNumber":1,"status":{"idle":{}},"countdownSeconds":1500,"phase":"shortBreak"}"#
    static let pomodoroRunning = #"{"phase":"shortBreak","status":{"running":{"end":819800600.3}},"countdownSeconds":1500,"isPomodoro":true,"pomodoro":{"longBreakSeconds":1800,"sessionsBeforeLongBreak":3,"focusSeconds":3000,"shortBreakSeconds":600},"startedAt":819800000.3,"focusNumber":1}"#
    static let pomodoroPaused = #"{"phase":"shortBreak","status":{"paused":{"remaining":540}},"countdownSeconds":1500,"isPomodoro":true,"pomodoro":{"shortBreakSeconds":600,"focusSeconds":3000,"longBreakSeconds":1800,"sessionsBeforeLongBreak":3},"startedAt":819800000.3,"focusNumber":1}"#
    static let pomodoroFinished = #"{"focusNumber":2,"phase":"focus","status":{"idle":{}},"pomodoro":{"longBreakSeconds":1800,"sessionsBeforeLongBreak":3,"focusSeconds":3000,"shortBreakSeconds":600},"isPomodoro":true,"lastFinish":"shortBreak","countdownSeconds":1500}"#
    /// The running one in a focus session: the same shape.
    static let focusRunning = #"{"phase":"focus","status":{"running":{"end":819803000.3}},"countdownSeconds":1500,"isPomodoro":true,"pomodoro":{"longBreakSeconds":1800,"sessionsBeforeLongBreak":3,"focusSeconds":3000,"shortBreakSeconds":600},"startedAt":819800000.3,"focusNumber":1}"#
}
