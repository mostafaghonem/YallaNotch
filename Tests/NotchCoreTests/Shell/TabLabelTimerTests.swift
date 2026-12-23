import Foundation
import Testing
@testable import NotchCore

struct TabLabelTimerTests {
    let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    /// Resting on Music long enough for its name.
    private func showingMusic() -> TabLabelTimer {
        var label = TabLabelTimer()
        label.hover(.music, isOver: true, now: start)
        label.deadlineReached(now: at(0.15))
        return label
    }

    @Test func aNameShowsAfterThePointerHasRested() {
        var label = TabLabelTimer()
        label.hover(.music, isOver: true, now: start)
        #expect(label.shown == nil)
        #expect(label.deadline == at(0.15))
        label.deadlineReached(now: at(0.149))
        #expect(label.shown == nil)
        label.deadlineReached(now: at(0.15))
        #expect(label.shown == .music)
        #expect(label.deadline == nil)
    }

    @Test func aPointerThatOnlyPassesShowsNothing() {
        var label = TabLabelTimer()
        label.hover(.music, isOver: true, now: start)
        label.hover(.music, isOver: false, now: at(0.05))
        #expect(label.deadline == nil)
        label.deadlineReached(now: at(1))
        #expect(label.shown == nil)
    }

    @Test func theNextTabsNameShowsAtOnceAcrossTheGapBetweenThem() {
        var label = showingMusic()
        label.hover(.music, isOver: false, now: at(1))
        #expect(label.shown == .music)
        label.hover(.timer, isOver: true, now: at(1.02))
        #expect(label.shown == .timer)
        #expect(label.deadline == nil)
    }

    @Test func leavingTheTabsTakesTheNameAway() {
        var label = showingMusic()
        label.hover(.music, isOver: false, now: at(1))
        #expect(label.deadline == at(1.1))
        label.deadlineReached(now: at(1.1))
        #expect(label.shown == nil)
        label.hover(.timer, isOver: true, now: at(2))
        #expect(label.shown == nil)
    }

    @Test func aLateExitOfTheTabBeforeChangesNothing() {
        var label = showingMusic()
        label.hover(.timer, isOver: true, now: at(1))
        label.hover(.music, isOver: false, now: at(1))
        #expect(label.shown == .timer)
        #expect(label.deadline == nil)
    }

    @Test func keyboardFocusShowsTheNameAtOnce() {
        var label = TabLabelTimer()
        label.focus(.tray, now: start)
        #expect(label.shown == .tray)
        label.focus(nil, now: at(1))
        #expect(label.shown == nil)
    }

    @Test func thePointerWinsOverFocusAndGivesItBack() {
        var label = showingMusic()
        label.focus(.tray, now: at(1))
        #expect(label.shown == .music)
        label.hover(.music, isOver: false, now: at(2))
        label.deadlineReached(now: at(2.1))
        #expect(label.shown == .tray)
    }
}
