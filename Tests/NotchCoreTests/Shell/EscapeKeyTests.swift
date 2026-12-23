import Testing
@testable import NotchCore

struct EscapeKeyTests {
    @Test func closesWhenNothingIsBeingTyped() {
        #expect(EscapeKey.action(isEditing: false, isRepeat: false, isTabHoldingIt: false) == .closeSurface)
    }

    @Test(arguments: [false, true])
    func belongsToTheFieldWhileTyping(isRepeat: Bool) {
        #expect(EscapeKey.action(isEditing: true, isRepeat: isRepeat, isTabHoldingIt: false) == .passToField)
    }

    /// Holding the key down ends the edit, and must not go on to close the surface.
    @Test func aHeldKeyClosesNothing() {
        #expect(EscapeKey.action(isEditing: false, isRepeat: true, isTabHoldingIt: false) == .ignore)
    }

    @Test func closesWhatTheTabHasOpenBeforeTheSurface() {
        #expect(EscapeKey.action(isEditing: false, isRepeat: false, isTabHoldingIt: true) == .closeInTab)
    }

    @Test func aFieldComesBeforeWhatTheTabHasOpen() {
        #expect(EscapeKey.action(isEditing: true, isRepeat: false, isTabHoldingIt: true) == .passToField)
    }

    @Test func aHeldKeyClosesNothingInTheTabEither() {
        #expect(EscapeKey.action(isEditing: false, isRepeat: true, isTabHoldingIt: true) == .ignore)
    }
}
