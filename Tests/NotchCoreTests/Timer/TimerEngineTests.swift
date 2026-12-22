import Foundation
import Testing
@testable import NotchCore

/// A start with a fraction of a second, as real dates have.
private let t0 = Date(timeIntervalSinceReferenceDate: 819_800_000.3)

private func countdown(_ seconds: Int) -> TimerEngine {
    var engine = TimerEngine()
    engine.select(.countdown(seconds: seconds))
    return engine
}

private func pomodoro() -> TimerEngine {
    var engine = TimerEngine()
    engine.select(.pomodoro(PomodoroConfig()))
    return engine
}

struct TimerEngineTests {
    @Test func startsIdleAt25Minutes() {
        let engine = TimerEngine()
        #expect(engine.mode == .countdown(seconds: 1500))
        #expect(engine.status == .idle)
        #expect(engine.remaining(now: t0) == 1500)
    }

    @Test func pomodoroDefaults() {
        let config = PomodoroConfig()
        #expect(config.focusSeconds == 25 * 60)
        #expect(config.shortBreakSeconds == 5 * 60)
        #expect(config.longBreakSeconds == 15 * 60)
        #expect(config.sessionsBeforeLongBreak == 4)
    }

    @Test func showsTheFullLengthAtTheStartAndOneSecondUntilTheEnd() {
        var engine = countdown(1500)
        engine.start(now: t0)
        #expect(engine.wholeSeconds(now: t0) == 1500)
        #expect(engine.wholeSeconds(now: t0 + 0.5) == 1500)
        #expect(engine.wholeSeconds(now: t0 + 1) == 1499)
        #expect(engine.wholeSeconds(now: t0 + 1499.5) == 1)
    }

    @Test func pauseAndResumeKeepTheRemainingTime() {
        var engine = countdown(600)
        engine.start(now: t0)
        engine.pause(now: t0 + 100)
        #expect(engine.remaining(now: t0 + 100) == engine.remaining(now: t0 + 9000))
        #expect(engine.wholeSeconds(now: t0 + 9000) == 500)
        #expect(engine.tick(now: t0 + 9000) == [])
        engine.resume(now: t0 + 9000)
        #expect(engine.wholeSeconds(now: t0 + 9000) == 500)
        #expect(engine.tick(now: t0 + 9499) == [])
        #expect(engine.tick(now: t0 + 9500) == [.finished(.countdown, seconds: 600)])
    }

    @Test func aWakeLongAfterTheEndFinishesExactlyOnce() {
        var engine = countdown(300)
        engine.start(now: t0)
        #expect(engine.tick(now: t0 + 86_400) == [.finished(.countdown, seconds: 300)])
        #expect(engine.tick(now: t0 + 86_401) == [])
        #expect(engine.status == .idle)
        #expect(engine.lastFinish == .countdown)
        #expect(engine.wholeSeconds(now: t0 + 86_401) == 300)
    }

    @Test func aClockSetBackNeverGivesMoreThanTheFullLength() {
        var engine = countdown(300)
        engine.start(now: t0)
        let earlier = t0 - 3600
        #expect(engine.wholeSeconds(now: earlier) == 300)
        #expect(engine.tick(now: earlier) == [])
        // Counting again from the new time, not frozen until the old one comes back.
        #expect(engine.wholeSeconds(now: earlier + 10) == 290)
    }

    @Test func actionsOutOfPlaceDoNothing() {
        var engine = countdown(60)
        let idle = engine
        engine.pause(now: t0)
        engine.resume(now: t0)
        engine.skip()
        #expect(engine == idle)
        engine.start(now: t0)
        let running = engine
        engine.start(now: t0 + 10)
        engine.select(.pomodoro(PomodoroConfig()))
        engine.setCountdown(minutes: 5)
        #expect(engine == running)
        engine.pause(now: t0 + 60)
        #expect(engine == running, "an ended timer finishes, it does not pause")
    }

    @Test func customDurationIsHeldBetween1And180Minutes() {
        var engine = TimerEngine()
        engine.setCountdown(minutes: 0)
        #expect(engine.length == 60)
        engine.setCountdown(minutes: 500)
        #expect(engine.length == 180 * 60)
    }

    @Test func resetReturnsToTheStartOfTheCurrentSession() {
        var engine = pomodoro()
        engine.skip()
        engine.start(now: t0)
        engine.reset()
        #expect(engine.status == .idle)
        #expect(engine.session == .shortBreak)
        #expect(engine.remaining(now: t0) == 300)
    }

    @Test func pomodoroOrderWithTheLongBreakAndTheWrap() {
        var engine = pomodoro()
        var now = t0
        var seen: [String] = []
        for _ in 0..<9 {
            seen.append("\(engine.session.rawValue) \(engine.focusNumber) \(engine.completedFocusCount)")
            engine.start(now: now)
            now += TimeInterval(engine.length)
            #expect(engine.tick(now: now).count == 1)
            #expect(engine.status == .idle, "the next session waits to be started")
        }
        #expect(seen == [
            "focus 1 0", "shortBreak 1 1", "focus 2 1", "shortBreak 2 2", "focus 3 2", "shortBreak 3 3",
            "focus 4 3", "longBreak 4 4", "focus 1 0",
        ])
    }

    @Test func sleepingThroughSeveralSessionsFinishesOnlyTheRunningOne() {
        var engine = pomodoro()
        engine.start(now: t0)
        #expect(engine.tick(now: t0 + 86_400) == [.finished(.focus, seconds: 1500)])
        #expect(engine.session == .shortBreak)
        #expect(engine.lastFinish == .focus)
        #expect(engine.tick(now: t0 + 90_000) == [])
    }

    @Test func skipMovesOnWithoutAnEvent() {
        var engine = pomodoro()
        engine.start(now: t0)
        engine.skip()
        #expect(engine.session == .shortBreak)
        #expect(engine.status == .idle)
        #expect(engine.lastFinish == nil)
        #expect(engine.tick(now: t0 + 9999) == [])
        for _ in 0..<7 { engine.skip() }
        #expect(engine.session == .focus)
        #expect(engine.focusNumber == 1)
    }

    @Test func theFinishRecordIsClearedByTheNextAction() {
        func finished() -> TimerEngine {
            var engine = pomodoro()
            engine.start(now: t0)
            _ = engine.tick(now: t0 + 2000)
            return engine
        }
        var engine = finished()
        engine.start(now: t0 + 2001)
        #expect(engine.lastFinish == nil)
        engine = finished()
        engine.reset()
        #expect(engine.lastFinish == nil)
        engine = finished()
        engine.skip()
        #expect(engine.lastFinish == nil)
        engine = finished()
        engine.select(.countdown(seconds: 300))
        #expect(engine.lastFinish == nil)
    }

    @Test func switchingModeKeepsTheDurationAndTheCycle() {
        var engine = countdown(600)
        engine.select(.pomodoro(PomodoroConfig()))
        engine.skip()
        engine.select(.countdown(seconds: engine.countdownSeconds))
        #expect(engine.length == 600)
        engine.select(.pomodoro(PomodoroConfig()))
        #expect(engine.session == .shortBreak)
    }

    @Test func theAppIsHeldAwakeFromAppNapOnlyWhileATimerRuns() {
        var engine = countdown(60)
        #expect(!engine.holdsOffAppNap)
        engine.start(now: t0)
        #expect(engine.holdsOffAppNap)
        engine.pause(now: t0 + 1)
        #expect(!engine.holdsOffAppNap)
        engine.resume(now: t0 + 2)
        #expect(engine.holdsOffAppNap)
        engine.reset()
        #expect(!engine.holdsOffAppNap)
        engine.start(now: t0)
        _ = engine.tick(now: t0 + 61)
        #expect(!engine.holdsOffAppNap)
    }

    @Test func startedAtIsSetWhileATimerIsUnderWay() {
        var engine = countdown(600)
        #expect(engine.startedAt == nil)
        engine.start(now: t0)
        engine.pause(now: t0 + 1)
        engine.resume(now: t0 + 2)
        #expect(engine.startedAt == t0)
        engine.reset()
        #expect(engine.startedAt == nil)
    }
}
