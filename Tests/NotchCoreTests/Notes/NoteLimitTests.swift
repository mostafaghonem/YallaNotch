import Foundation
import Testing
@testable import NotchCore

struct NoteLimitTests {
    private let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"

    private func cut(_ insertion: String, at location: Int, _ length: Int = 0, in text: String) -> String? {
        NoteLimit.cut(insertion, replacing: NSRange(location: location, length: length), in: text, longest: 5)
    }

    @Test func whatFitsIsLeftAlone() {
        #expect(cut("cd", at: 2, in: "ab") == nil)
        #expect(cut("cde", at: 2, in: "ab") == nil)
    }

    @Test func theRestIsCut() {
        #expect(cut("cdefg", at: 2, in: "ab") == "cde")
        #expect(cut("xy", at: 1, in: "abcde") == "")
    }

    @Test func aSelectionMakesRoom() {
        #expect(cut("123", at: 1, 2, in: "abcde") == "12")
    }

    @Test func neverInsideACharacter() {
        #expect(cut("\(family)\(family)", at: 4, in: "abcd") == family)
        #expect(cut("x\(family)", at: 4, in: "abcd") == "x")
    }

    @Test func aMarkOnTheLastLetterStillFits() {
        // Fatha joins the beh before it, so no character is added.
        #expect(cut("\u{064E}", at: 5, in: "abcd\u{0628}") == nil)
    }

    @Test func takingAwayIsAlwaysAllowed() {
        #expect(cut("", at: 0, 1, in: "abcdefgh") == nil)
    }

    @Test func theLimitOfANoteIsTheUsualOne() {
        let full = String(repeating: "a", count: Note.longestText)
        #expect(NoteLimit.cut("b", replacing: NSRange(location: 0, length: 0), in: full) == "")
    }
}
