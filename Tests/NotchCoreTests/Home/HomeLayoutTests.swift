import Foundation
import Testing

@testable import NotchCore

struct HomeLayoutTests {
    @Test func triesBothLayoutsBeforeLeavingACardOut() {
        #expect(
            HomeLayout.attempts(cards: 3).map { "\($0.cards)\($0.isCompact ? "c" : "r")" }
                == ["3r", "3c", "2r", "2c", "1r", "1c"])
        #expect(HomeLayout.attempts(cards: 0).isEmpty)
    }

    @Test(arguments: [(90.0, 120.0), (150, 150), (400, 220)])
    func aRoomyCardKeepsItsWidthHeldToTheRange(ideal: Double, expected: Double) {
        let width = HomeLayout.width(ideal: ideal, shrinks: false, roomy: 120...220, isCompact: false)
        #expect(width == HomeLayout.CardWidth(minimum: expected, preferred: expected))
    }

    @Test(arguments: [(90.0, 120.0, 120.0), (150, 150, 150), (400, 160, 220)])
    func aCompactCardIsPromisedLess(ideal: Double, minimum: Double, preferred: Double) {
        let width = HomeLayout.width(ideal: ideal, shrinks: false, roomy: 120...220, isCompact: true)
        #expect(width == HomeLayout.CardWidth(minimum: minimum, preferred: preferred))
    }

    @Test(arguments: [false, true])
    func aCardThatShrinksNeedsOnlyTheMinimum(isCompact: Bool) {
        let width = HomeLayout.width(ideal: 400, shrinks: true, roomy: 120...220, isCompact: isCompact)
        #expect(width == HomeLayout.CardWidth(minimum: 120, preferred: 220))
    }

    @Test(arguments: [(-5.0, 160.0, 160.0), (0, 160, 160), (5, 162, 163), (70, 220, 163), (500, 220, 163)])
    func spareWidthGoesFirstToTheCardThatLacksLeast(spare: Double, first: Double, second: Double) {
        let cards = [
            HomeLayout.CardWidth(minimum: 160, preferred: 220),
            HomeLayout.CardWidth(minimum: 160, preferred: 163),
        ]
        #expect(HomeLayout.widths(cards, sharing: spare) == [first, second])
    }

    @Test func cardsHaveAnOrderOfTheirOwn() {
        let tabs: [ModuleID] = [.music, .timer, .calendar, .tasks, .prayer]
        #expect(HomeLayout.order(tabs) == [.prayer, .tasks, .music, .timer, .calendar])
    }

    @Test func theOtherCardsFollowInTheOrderGiven() {
        #expect(HomeLayout.order([.tray, .calendar, .camera, .prayer]) == [.prayer, .calendar, .tray, .camera])
        #expect(HomeLayout.order([.camera, .tray]) == [.camera, .tray])
        #expect(HomeLayout.order([]) == [])
    }
}
