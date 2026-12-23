import Foundation
import Testing
@testable import NotchCore

private let t0 = Date(timeIntervalSinceReferenceDate: 819_800_000.3)

struct TimerRulerTests {
    @Test func theScaleFollowsTheLength() {
        #expect(TimerRuler(lengthSeconds: 60) == .small)
        #expect(TimerRuler(lengthSeconds: 3600) == .small)
        #expect(TimerRuler(lengthSeconds: 3601) == .large)
        #expect(TimerRuler.small.maxMinutes == 60)
        #expect(TimerRuler.large.maxMinutes == 180)
    }

    @Test func placesRunFromNothingToTheEnd() {
        #expect(TimerRuler.small.place(ofSeconds: 0) == 0)
        #expect(TimerRuler.small.place(ofSeconds: 1500) == 25.0 / 60)
        #expect(TimerRuler.small.place(ofSeconds: 9999) == 1)
        #expect(TimerRuler.large.place(ofSeconds: 5400) == 0.5)
    }

    @Test(arguments: [(0.0, 1), (-1.0, 1), (0.001, 1), (25.0 / 60, 25), (25.4 / 60, 25), (25.6 / 60, 26), (2.0, 60)] as [(Double, Int)])
    func theSmallScaleSnapsToMinutes(_ place: Double, _ minutes: Int) {
        #expect(TimerRuler.small.minutes(at: place) == minutes)
    }

    @Test(arguments: [(0.0, 1), (0.5, 90), (92.0 / 180, 90), (93.0 / 180, 95), (2.0, 180)] as [(Double, Int)])
    func theLargeScaleSnapsToFives(_ place: Double, _ minutes: Int) {
        #expect(TimerRuler.large.minutes(at: place) == minutes)
    }

    @Test func ticks() {
        let small = TimerRuler.small.ticks
        #expect(small.count == 61)
        #expect(small.filter(\.isMajor).map(\.minute) == Array(stride(from: 0, through: 60, by: 5)))
        #expect(small.last == .init(minute: 60, place: 1, isMajor: true))
        let large = TimerRuler.large.ticks
        #expect(large.count == 37)
        #expect(large.filter(\.isMajor).map(\.minute) == Array(stride(from: 0, through: 180, by: 15)))
    }

    private func drag(_ minutes: Int = 25, _ limits: ClosedRange<Int> = 1...180) -> TimerRulerDrag {
        TimerRulerDrag(lengthSeconds: minutes * 60, limits: limits)
    }

    @Test func draggingGivesTheMinutesUnderThePointer() {
        var drag = drag()
        #expect(drag.minutes == 25)
        drag.move(to: 0.5, now: t0)
        #expect(drag.minutes == 30)
        drag.move(to: -3, now: t0)
        #expect(drag.minutes == 1)
        #expect(drag.deadline == nil)
    }

    @Test func reachingTheEndIsNotBeyondIt() {
        var drag = drag()
        drag.move(to: 1, now: t0)
        #expect(drag.minutes == 60)
        #expect(drag.deadline == nil)
    }

    @Test func holdingBeyondTheEndGoesOverToTheLargeScale() {
        var drag = drag()
        drag.move(to: 1.02, now: t0)
        #expect(drag.ruler == .small)
        #expect(drag.deadline == t0 + 0.5)
        drag.move(to: 1.05, now: t0 + 0.3)
        #expect(drag.deadline == t0 + 0.5, "moving beyond does not start over")
        drag.deadlineReached(now: t0 + 0.4)
        #expect(drag.ruler == .small)
        drag.deadlineReached(now: t0 + 0.5)
        #expect(drag.ruler == .large)
        #expect(drag.minutes == 180)
        #expect(drag.deadline == nil)
    }

    @Test func comingBackBeforeTheHoldIsOverStartsAgain() {
        var drag = drag()
        drag.move(to: 1.1, now: t0)
        drag.move(to: 0.9, now: t0 + 0.4)
        #expect(drag.deadline == nil)
        drag.move(to: 1.1, now: t0 + 0.6)
        #expect(drag.ruler == .small)
        drag.move(to: 1.1, now: t0 + 1.1)
        #expect(drag.ruler == .large)
    }

    @Test func theScaleDoesNotComeBackDuringTheDrag() {
        var drag = drag()
        drag.move(to: 1.1, now: t0)
        drag.deadlineReached(now: t0 + 1)
        drag.move(to: 0.1, now: t0 + 2)
        #expect(drag.ruler == .large)
        #expect(drag.minutes == 20)
        #expect(self.drag(20).ruler == .small, "the next drag of a short length is small again")
        #expect(self.drag(90).ruler == .large)
    }

    @Test func theSessionsLimitsHold() {
        var shortBreak = drag(5, 1...60)
        shortBreak.move(to: 1.5, now: t0)
        #expect(shortBreak.deadline == nil, "nothing longer to go over to")
        #expect(shortBreak.minutes == 60)
        var focus = drag(25, 5...120)
        focus.move(to: 0, now: t0)
        #expect(focus.minutes == 5)
        focus.move(to: 1.5, now: t0)
        focus.deadlineReached(now: t0 + 1)
        #expect(focus.minutes == 120)
    }
}
