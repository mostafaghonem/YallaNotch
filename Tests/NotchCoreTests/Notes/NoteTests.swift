import Foundation
import Testing
@testable import NotchCore

struct NoteTests {
    private func titled(_ text: String) -> String? {
        Note(text: text, colour: .yellow, createdAt: .distantPast, changedAt: .distantPast).title
    }

    @Test func theTitleIsTheFirstLineWithSomethingOnIt() {
        #expect(titled("\n\n   \n  Hello  \nWorld") == "Hello")
        #expect(titled("one\r\ntwo") == "one")
    }

    @Test func aTitleWithNothingToSeeHasNoTitle() {
        #expect(titled("") == nil)
        #expect(titled("   ") == nil)
        #expect(titled(" \n\t\n ") == nil)
    }

    @Test func aTitleIsAtMostFortyCharacters() {
        let title = titled(String(repeating: "a", count: 45))
        #expect(title == String(repeating: "a", count: 40))
    }

    @Test func aTitleCutAtASpaceHasNoSpaceAtTheEnd() {
        let text = String(repeating: "a", count: 39) + " bbb"
        #expect(titled(text) == String(repeating: "a", count: 39))
    }
}
