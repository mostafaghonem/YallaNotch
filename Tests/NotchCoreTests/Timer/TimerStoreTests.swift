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
        ("focusNumber", "0"), ("focusNumber", "9"), ("status", #"{"paused":{"remaining":-1}}"#),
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
}
