import Foundation
import Testing

@testable import NotchCore

private let start = Date(timeIntervalSince1970: 0)

struct AllowPinTests {
    @Test func holdsWhileTheSystemAsks() {
        var pin = AllowPin()
        #expect(!pin.isHeld)
        pin.asked()
        #expect(pin.isHeld)
        #expect(pin.deadline == nil)
    }

    @Test func accessGivenKeepsHoldingLongEnoughToComeBack() {
        var pin = AllowPin()
        pin.asked()
        pin.answered(granted: true, now: start)
        #expect(pin.isHeld)
        #expect(pin.deadline == start.addingTimeInterval(5))
        pin.deadlineReached(now: start.addingTimeInterval(4.9))
        #expect(pin.isHeld)
        pin.deadlineReached(now: start.addingTimeInterval(5))
        #expect(!pin.isHeld)
        #expect(pin.deadline == nil)
    }

    @Test func accessRefusedReleasesAtOnce() {
        var pin = AllowPin()
        pin.asked()
        pin.answered(granted: false, now: start)
        #expect(!pin.isHeld)
        #expect(pin.deadline == nil)
    }

    @Test(arguments: [false, true])
    func hidingTheTabReleases(answered: Bool) {
        var pin = AllowPin()
        pin.asked()
        if answered { pin.answered(granted: true, now: start) }
        pin.hidden()
        #expect(!pin.isHeld)
        #expect(pin.deadline == nil)
    }

    @Test func anAnswerAfterTheTabWasHiddenHoldsNothing() {
        var pin = AllowPin()
        pin.asked()
        pin.hidden()
        pin.answered(granted: true, now: start)
        #expect(!pin.isHeld)
        #expect(pin.deadline == nil)
    }

    @Test func aLateDeadlineLeavesTheNextAskAlone() {
        var pin = AllowPin()
        pin.asked()
        pin.answered(granted: true, now: start)
        pin.hidden()
        pin.asked()
        pin.deadlineReached(now: start.addingTimeInterval(60))
        #expect(pin.isHeld)
    }
}
