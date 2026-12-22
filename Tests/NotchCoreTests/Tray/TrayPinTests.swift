import Testing
@testable import NotchCore

struct TrayPinTests {
    @Test func staysPinnedWhileAnyReasonHolds() {
        var pin = TrayPin()
        let drag = pin.begin(.outgoingDrag)
        let share = pin.begin(.airDrop)
        pin.end(drag)
        #expect(pin.isPinned)
        pin.end(share)
        #expect(!pin.isPinned)
    }

    @Test func endingTwiceOrLateReleasesNothingElse() {
        var pin = TrayPin()
        let first = pin.begin(.airDrop)
        let second = pin.begin(.airDrop)
        pin.end(first)
        #expect(pin.isPinned)
        pin.end(second)
        pin.end(second)
        #expect(!pin.isPinned)
    }

    @Test func endsAReasonWhateverItsSession() {
        var pin = TrayPin()
        _ = pin.begin(.incomingDrag)
        pin.end(.incomingDrag)
        #expect(!pin.isPinned)
    }

    @Test func releasesEverything() {
        var pin = TrayPin()
        _ = pin.begin(.incomingDrag)
        _ = pin.begin(.airDrop)
        pin.releaseAll()
        #expect(!pin.isPinned)
    }
}
