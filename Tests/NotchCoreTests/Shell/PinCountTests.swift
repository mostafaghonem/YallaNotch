import Testing

@testable import NotchCore

struct PinCountTests {
    @Test func staysPinnedUntilEveryPinIsReleased() {
        var pins = PinCount()
        // `set` answers whether `isPinned` changed.
        var changes = [pins.set(true), pins.set(true), pins.set(false)]
        #expect(pins.isPinned)
        changes.append(pins.set(false))
        #expect(!pins.isPinned)
        #expect(changes == [true, false, false, true])
    }

    @Test func anExtraReleaseDoesNotEatTheNextPin() {
        var pins = PinCount()
        let changes = [pins.set(false), pins.set(true)]
        #expect(changes == [false, true])
        #expect(pins.isPinned)
    }
}
