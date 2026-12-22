import Testing
@testable import NotchCore

struct EscapeKeyTests {
    @Test func closesWhenNothingIsBeingTyped() {
        #expect(EscapeKey.action(isEditing: false, isRepeat: false) == .closeSurface)
    }

    @Test(arguments: [false, true])
    func belongsToTheFieldWhileTyping(isRepeat: Bool) {
        #expect(EscapeKey.action(isEditing: true, isRepeat: isRepeat) == .passToField)
    }

    /// Holding the key down ends the edit, and must not go on to close the surface.
    @Test func aHeldKeyClosesNothing() {
        #expect(EscapeKey.action(isEditing: false, isRepeat: true) == .ignore)
    }
}
