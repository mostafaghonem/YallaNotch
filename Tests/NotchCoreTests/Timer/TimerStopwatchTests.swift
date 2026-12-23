import Foundation
import Testing
@testable import NotchCore

private let t0 = Date(timeIntervalSinceReferenceDate: 819_800_000.3)

private func stopwatch() -> TimerEngine {
    var engine = TimerEngine()
    engine.select(.stopwatch)
    return engine
}

struct TimerStopwatchTests {
    @Test func countsUpFromItsStart() {
        var engine = stopwatch()
        #expect(engine.mode == .stopwatch)
        #expect(engine.session == .stopwatch)
        #expect(engine.elapsed(now: t0) == 0)
        engine.start(now: t0)
        #expect(engine.status == .counting(since: t0))
        #expect(engine.startedAt == t0)
        #expect(engine.wholeSeconds(now: t0 + 0.9) == 0)
        #expect(engine.wholeSeconds(now: t0 + 1) == 1)
        #expect(engine.wholeSeconds(now: t0 + 90_000) == 90_000)
    }

    @Test func pauseHoldsAndResumeGoesOnFromThere() {
        var engine = stopwatch()
        engine.start(now: t0)
        engine.pause(now: t0 + 10)
        #expect(engine.wholeSeconds(now: t0 + 5000) == 10)
        engine.resume(now: t0 + 5000)
        #expect(engine.wholeSeconds(now: t0 + 5003) == 13)
        #expect(engine.startedAt == t0)
        engine.reset()
        #expect(engine.status == .idle)
        #expect(engine.elapsed(now: t0 + 6000) == 0)
        #expect(engine.mode == .stopwatch)
    }

    @Test func neverFinishesNorHoldsOffAppNap() {
        var engine = stopwatch()
        engine.start(now: t0)
        #expect(!engine.holdsOffAppNap)
        #expect(engine.tick(now: t0 + 1_000_000) == [])
        #expect(engine.lastFinish == nil)
    }

    @Test func stopsShowingMoreAtItsLimit() {
        var engine = stopwatch()
        engine.start(now: t0)
        #expect(engine.wholeSeconds(now: t0 + 500_000) == 359_999)
        engine.pause(now: t0 + 500_000)
        #expect(engine.status == .held(elapsed: 500_000))
        #expect(engine.wholeSeconds(now: t0) == 359_999)
    }

    @Test func aClockSetBackNeverGivesANegativeTime() {
        var engine = stopwatch()
        engine.start(now: t0)
        #expect(engine.elapsed(now: t0 - 100) == 0)
        _ = engine.tick(now: t0 - 100)
        #expect(engine.wholeSeconds(now: t0 - 90) == 10, "and it goes on from there")
        engine.pause(now: t0 - 200)
        #expect(engine.status == .held(elapsed: 0))
    }

    @Test func theModeChangesOnlyWhileIdle() {
        var engine = stopwatch()
        engine.start(now: t0)
        engine.select(.countdown(seconds: 60))
        engine.skip()
        #expect(engine.mode == .stopwatch)
        engine.pause(now: t0 + 1)
        engine.select(.pomodoro(PomodoroConfig()))
        #expect(engine.mode == .stopwatch)
        engine.reset()
        engine.select(.countdown(seconds: 60))
        #expect(engine.mode == .countdown(seconds: 60))
    }

    @Test func theOtherModesKeepWhatTheyHad() {
        var engine = TimerEngine()
        engine.setCountdown(minutes: 10)
        engine.select(.pomodoro(PomodoroConfig()))
        engine.skip()
        engine.select(.stopwatch)
        #expect(engine.length == 0)
        #expect(engine.lengthLimits == nil)
        engine.select(.pomodoro(engine.pomodoro))
        #expect(engine.session == .shortBreak)
        #expect(engine.countdownSeconds == 600)
    }
}
