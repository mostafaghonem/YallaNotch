import Foundation
import Testing
@testable import NotchCore

struct MCPFocusTests {
    @Test func restoresWithoutChangingPreference() throws {
        let now = cairoAt(22, 9)
        var e = TimerEngine()
        #expect(try e.startMCPFocus(minutes: 40, now: now) == now.addingTimeInterval(2400))
        #expect(e.session == .focus && e.length == 2400 && e.pomodoro.focusSeconds == 1500)
        #expect(e.value(of: .focus) == 25)
        var copy = try JSONDecoder().decode(TimerEngine.self, from: JSONEncoder().encode(e))
        #expect(copy.isValid)
        let stopped = copy.stopMCPFocus()
        #expect(stopped)
        let stoppedAgain = copy.stopMCPFocus()
        #expect(!stoppedAgain)
        #expect(copy.length == 1500 && copy.status == .idle)
    }

    @Test func refusesToDisplaceUserWork() {
        let now = cairoAt(22, 9)
        for mode in [TimerMode.countdown(seconds: 120), .stopwatch, .pomodoro(.init())] {
            var e = TimerEngine()
            e.select(mode)
            if e.session == .focus {
                e.skip()
            } else {
                e.start(now: now)
                e.pause(now: now)
            }
            let before = e
            #expect(throws: MCPFailure.timerBusy) { try e.startMCPFocus(minutes: 25, now: now) }
            let stopped = e.stopMCPFocus()
            #expect(!stopped)
            #expect(e == before)
        }
    }

    @Test func hiddenBreakSurvives() {
        var e = TimerEngine()
        e.select(.pomodoro(.init()))
        e.skip()
        e.select(.stopwatch)
        let before = e
        #expect(throws: MCPFailure.timerBusy) { try e.startMCPFocus(minutes: 25, now: cairoAt(22, 9)) }
        #expect(e == before)
    }

    @Test func manualFocusCannotBeStopped() {
        var e = TimerEngine()
        e.select(.pomodoro(.init()))
        e.start(now: cairoAt(22, 9))
        let before = e
        let stopped = e.stopMCPFocus()
        #expect(!stopped)
        #expect(e == before)
    }

    @Test func finishesOnceAfterSleep() throws {
        var e = TimerEngine()
        let end = try e.startMCPFocus(minutes: 40, now: cairoAt(22, 9))
        let late = end.addingTimeInterval(3600)
        let events = e.tick(now: late)
        #expect(events == [.finished(.focus, seconds: 2400)])
        let laterEvents = e.tick(now: late)
        #expect(laterEvents.isEmpty)
        #expect(e.session == .shortBreak)
        #expect(e.focusToday(now: late, calendar: .current).seconds == 2400)
        e.skip()
        #expect(e.focusNumber == 2 && e.length == 1500)
    }

    @Test func pausedFocusCanBeStopped() throws {
        var e = TimerEngine()
        let now = cairoAt(22, 9)
        _ = try e.startMCPFocus(minutes: 40, now: now)
        e.pause(now: now)
        let stopped = e.stopMCPFocus()
        #expect(stopped)
        #expect(e.length == 1500 && e.status == .idle)
    }
}
