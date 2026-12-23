import Foundation
import Testing
@testable import NotchCore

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

    private func drag(_ minutes: Int, _ limits: ClosedRange<Int> = 1...180) -> TimerRulerDrag {
        TimerRulerDrag(lengthSeconds: minutes * 60, limits: limits)
    }

    @Test func draggingGivesTheMinutesUnderThePointer() {
        #expect(drag(25).minutes(at: 0.5) == 30)
        #expect(drag(90).minutes(at: 0.5) == 90)
    }

    @Test func beyondAnEndTheValueStaysAtThatEnd() {
        #expect(drag(25).minutes(at: -3) == 1)
        #expect(drag(25).minutes(at: 1.5) == 60)
        #expect(drag(90).minutes(at: 1.5) == 180)
    }

    @Test func theScaleIsTheOneTheDragBeganWith() {
        let long = drag(90)
        #expect(long.ruler == .large)
        #expect(long.minutes(at: 0.1) == 20)
        #expect(long.ruler == .large, "and stays so below 60")
        #expect(drag(20).ruler == .small, "the next drag of a short length is small")
        #expect(drag(60).ruler == .small)
    }

    @Test func theSessionsLimitsHold() {
        #expect(drag(5, 1...60).minutes(at: 1.5) == 60)
        #expect(drag(25, 5...120).minutes(at: 0) == 5)
        #expect(drag(90, 5...120).minutes(at: 1.5) == 120)
    }
}
