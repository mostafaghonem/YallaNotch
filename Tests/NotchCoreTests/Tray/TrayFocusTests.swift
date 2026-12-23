import Foundation
import Testing
@testable import NotchCore

struct TrayFocusTests {
    let items = [UUID(), UUID(), UUID()]

    @Test func tabWalksTheItemsAndGoesRound() {
        #expect(TrayFocus.step(from: items[0], in: items, backwards: false) == items[1])
        #expect(TrayFocus.step(from: items[2], in: items, backwards: false) == items[0])
        #expect(TrayFocus.step(from: items[0], in: items, backwards: true) == items[2])
    }

    @Test func withoutFocusTabStartsAtTheNearEnd() {
        #expect(TrayFocus.step(from: nil, in: items, backwards: false) == items[0])
        #expect(TrayFocus.step(from: UUID(), in: items, backwards: true) == items[2])
        #expect(TrayFocus.step(from: nil, in: [], backwards: false) == nil)
    }

    @Test func removingTheFocusedItemFocusesTheNextElseTheOneBefore() {
        #expect(TrayFocus.after(removing: items[0], from: items) == items[1])
        #expect(TrayFocus.after(removing: items[1], from: items) == items[2])
        #expect(TrayFocus.after(removing: items[2], from: items) == items[1])
        #expect(TrayFocus.after(removing: items[0], from: [items[0]]) == nil)
    }
}
