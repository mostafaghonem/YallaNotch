import Foundation
import Testing
@testable import NotchCore

struct NoteChoiceTests {
    private let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    @Test func theChosenOneStays() {
        #expect(NoteChoice.after(b, from: [a, b], to: [a, b, c]) == b)
    }

    @Test func afterADeleteTheOneInItsPlace() {
        #expect(NoteChoice.after(b, from: [a, b, c], to: [a, c]) == c)
        #expect(NoteChoice.after(c, from: [a, b, c], to: [a, b]) == b)
        #expect(NoteChoice.after(a, from: [a], to: []) == nil)
    }

    @Test func pastOthersThatWentTooAtTheSameTime() {
        #expect(NoteChoice.after(b, from: [a, b, c, d], to: [a, d]) == d)
    }

    @Test func aNoteThatIsNoLongerThereGivesTheNewest() {
        // As on reopening: the list it was in is gone.
        #expect(NoteChoice.after(d, from: [], to: [a, b]) == b)
        #expect(NoteChoice.after(nil, from: [], to: [a, b]) == b)
        #expect(NoteChoice.after(nil, from: [], to: []) == nil)
    }

    @Test func undoShowsWhatCameBack() {
        #expect(NoteChoice.afterUndo(c, deletedLast: b, from: [a, c], to: [a, b, c]) == b)
        #expect(NoteChoice.afterUndo(nil, deletedLast: b, from: [], to: [a, b]) == b)
        #expect(NoteChoice.afterUndo(c, deletedLast: d, from: [a, c], to: [a, b, c]) == b)
        #expect(NoteChoice.afterUndo(c, deletedLast: b, from: [a, c], to: [a, c]) == c)
    }
}
