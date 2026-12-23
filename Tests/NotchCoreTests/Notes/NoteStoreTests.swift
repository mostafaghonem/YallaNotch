import Foundation
import Testing
@testable import NotchCore

struct NoteStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "notes-\(UUID().uuidString)")
    private var file: URL { folder.appending(path: "notes.json") }
    private let t0 = Date(timeIntervalSince1970: 1_000)
    private let t1 = Date(timeIntervalSince1970: 2_000)
    private let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"
    private let beh = "\u{0628}\u{064E}"

    private func opened(_ url: URL? = nil) -> NoteStore {
        var store = NoteStore(file: url ?? file)
        store.load()
        return store
    }

    private func texts(_ store: NoteStore) -> [String] {
        store.notes.map(\.text)
    }

    private func names() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func writeNotes(_ notes: [Note]) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(notes).write(to: file)
    }

    /// Adds a note, failing the test when the store is full.
    private func made(_ store: inout NoteStore, now: Date) throws -> Note.ID {
        let id = store.add(now: now)
        return try #require(id)
    }

    /// Adds a note and gives it this text, so that the next add makes a new note.
    private func added(_ text: String, to store: inout NoteStore, now: Date = Date(timeIntervalSince1970: 1_000)) throws -> Note.ID {
        let id = try made(&store, now: now)
        store.setText(text, of: id, now: now)
        return id
    }

    private func filled(_ count: Int, in store: inout NoteStore) throws {
        for number in 0..<count {
            _ = try added("n\(number)", to: &store)
        }
    }

    @Test func writesNothingUntilSomethingChanges() {
        let store = opened()
        #expect(store.notes.isEmpty)
        #expect(store.trouble == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func keepsNotesInTheOrderTheyWereMadeAcrossReopening() throws {
        var store = opened()
        _ = try added("first", to: &store)
        _ = try added("second", to: &store)
        store.save()
        #expect(texts(opened()) == ["first", "second"])
    }

    @Test func typedTextIsSavedOnlyBySave() throws {
        var store = opened()
        _ = try added("draft", to: &store)
        #expect(store.hasUnsavedText)
        #expect(texts(opened()) == [""])
        store.save()
        #expect(!store.hasUnsavedText)
        #expect(texts(opened()) == ["draft"])
    }

    @Test func saveWithoutChangesWritesNothing() throws {
        var store = opened()
        _ = try added("kept", to: &store)
        store.save()
        try FileManager.default.removeItem(at: file)
        store.save()
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aTextOfTwentyThousandCharactersIsKeptWhole() throws {
        var store = opened()
        let id = try made(&store, now: t0)
        let exact = String(repeating: "a", count: 20_000)
        store.setText(exact, of: id, now: t0)
        #expect(texts(store) == [exact])
    }

    @Test func alongerTextIsCutToTwentyThousandCharacters() throws {
        var store = opened()
        let id = try made(&store, now: t0)
        store.setText(String(repeating: "a", count: 20_001), of: id, now: t0)
        #expect(store.notes.first?.text.count == 20_000)
    }

    @Test func aCutNeverSplitsAnEmojiFamily() throws {
        var store = opened()
        let id = try made(&store, now: t0)
        store.setText(String(repeating: "a", count: 19_999) + family + "x", of: id, now: t0)
        #expect(store.notes.first?.text == String(repeating: "a", count: 19_999) + family)
    }

    @Test func aCutNeverSplitsALetterFromItsMarks() throws {
        var store = opened()
        let id = try made(&store, now: t0)
        store.setText(String(repeating: "a", count: 19_999) + beh + "x", of: id, now: t0)
        let text = try #require(store.notes.first?.text)
        #expect(text.count == 20_000)
        #expect(text.last == Character(beh))
    }

    @Test func sameTextChangesNothingAndKeepsItsTime() throws {
        var store = opened()
        let id = try made(&store, now: t0)
        store.setText("x", of: id, now: t0)
        store.save()
        store.setText("x", of: id, now: t1)
        #expect(store.notes.first?.changedAt == t0)
        #expect(!store.hasUnsavedText)
    }

    @Test func newTextMovesItsTime() throws {
        var store = opened()
        let id = try made(&store, now: t0)
        store.setText("y", of: id, now: t1)
        #expect(store.notes.first?.changedAt == t1)
        #expect(store.hasUnsavedText)
    }

    @Test func addGivesBackAnEmptyLastNoteInsteadOfASecondOne() throws {
        var store = opened()
        let first = try made(&store, now: t0)
        let second = store.add(now: t0)
        #expect(second == first)
        #expect(store.notes.count == 1)
    }

    @Test func coloursGoInTurnThenStartAgain() throws {
        var store = opened()
        var colours: [NoteColour] = []
        for number in 0..<7 {
            let id = try made(&store, now: t0)
            store.setText("n\(number)", of: id, now: t0)
            colours.append(try #require(store.notes.last?.colour))
        }
        #expect(colours == [.yellow, .green, .orange, .pink, .purple, .blue, .yellow])
    }

    @Test func aColourIsSavedAndCanBeChanged() throws {
        var store = opened()
        let id = try made(&store, now: t0)
        store.setColour(.blue, of: id)
        #expect(opened().notes.first?.colour == .blue)
    }

    @Test func undoPutsBackThreeFromTheMiddleWhereTheyWere() throws {
        var store = opened()
        try filled(5, in: &store)
        let ids = store.notes.map(\.id)
        store.remove(ids[1])
        store.remove(ids[2])
        store.remove(ids[3])
        #expect(texts(store) == ["n0", "n4"])
        store.undo()
        #expect(texts(store) == ["n0", "n1", "n2", "n3", "n4"])
        #expect(!store.canUndo)
        #expect(texts(opened()) == ["n0", "n1", "n2", "n3", "n4"])
    }

    @Test func committingEndsTheChanceToUndo() throws {
        var store = opened()
        try filled(2, in: &store)
        store.remove(store.notes[0].id)
        store.commitRemovals()
        store.undo()
        #expect(texts(store) == ["n1"])
    }

    @Test func undoWhenFullPutsBackNothingAboveThirty() throws {
        var store = opened()
        try filled(NoteStore.most, in: &store)
        store.remove(store.notes[0].id)
        _ = try added("new", to: &store)
        #expect(!store.canAdd)
        store.undo()
        #expect(store.notes.count == NoteStore.most)
        #expect(store.canUndo)
    }

    @Test func dropEmptyCorrectsWhereARemovedNoteGoesBack() throws {
        var store = opened()
        let empty = try added("x", to: &store)
        let bid = try added("B", to: &store)
        _ = try added("C", to: &store)
        store.setText("", of: empty, now: t0)
        store.remove(bid)
        store.dropEmpty()
        #expect(texts(store) == ["C"])
        store.undo()
        #expect(texts(store) == ["B", "C"])
    }

    @Test func dropEmptyRemovesNotesWithNothingToSeeAndSaves() throws {
        var store = opened()
        _ = try added("keep", to: &store)
        _ = try added("   ", to: &store)
        _ = try made(&store, now: t0)
        store.dropEmpty()
        #expect(texts(store) == ["keep"])
        #expect(texts(opened()) == ["keep"])
    }

    @Test func aFileOfThirtyOneIsKeptWholeButTakesNoMore() throws {
        try writeNotes((0..<31).map { Note(text: "n\($0)", colour: .yellow, createdAt: t0, changedAt: t0) })
        var store = opened()
        #expect(store.notes.count == 31)
        #expect(!store.canAdd)
        #expect(store.add(now: t0) == nil)
        #expect(store.notes.count == 31)
    }

    @Test func anUnknownColourReadsAsYellow() throws {
        let id = UUID().uuidString
        try write(#"[{"id":"\#(id)","text":"hi","colour":"teal","createdAt":0,"changedAt":0}]"#)
        #expect(opened().notes.first?.colour == .yellow)
    }

    @Test func aLaterNoteWithTheSameIdGetsANewId() throws {
        let id = UUID().uuidString
        try write(#"[{"id":"\#(id)","text":"first","colour":"green","createdAt":0,"changedAt":0},{"id":"\#(id)","text":"second","colour":"pink","createdAt":0,"changedAt":0}]"#)
        let store = opened()
        #expect(store.notes.count == 2)
        #expect(store.notes[0].id.uuidString == id)
        #expect(store.notes[1].id.uuidString != id)
        #expect(store.notes[1].text == "second")
        #expect(store.notes[1].colour == .pink)
    }

    @Test func aDamagedFileIsSetAsideOnceAndNeverOverwritten() throws {
        try write("first damage")
        var store = opened()
        #expect(store.trouble == .setAside)
        _ = try added("new", to: &store)
        try write("second damage")
        #expect(opened().trouble == .setAside)
        #expect(names() == ["notes.damaged-2.json", "notes.damaged.json"])
        let first = try String(contentsOf: folder.appending(path: "notes.damaged.json"), encoding: .utf8)
        #expect(first == "first damage")
    }

    @Test func anUnreadableFolderIsLeftAloneAndNothingIsSaved() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        var store = opened()
        #expect(store.trouble == .unreadable)
        _ = try added("kept in memory", to: &store)
        #expect(texts(store) == ["kept in memory"])
        #expect(names() == ["notes.json"])
    }

    @Test func saysWhenAChangeCouldNotBeSavedAndALaterSaveClearsIt() throws {
        // A file where the folder should be.
        try Data().write(to: folder)
        var store = NoteStore(file: file)
        _ = try added("kept", to: &store)
        #expect(store.trouble == .notSaved)
        #expect(store.hasUnsavedText)
        try FileManager.default.removeItem(at: folder)
        store.save()
        #expect(store.trouble == nil)
        #expect(texts(opened()) == ["kept"])
    }

    @Test func withoutAFileItKeepsNotesInMemory() throws {
        var store = NoteStore(file: nil)
        store.load()
        _ = try added("memory", to: &store)
        store.save()
        #expect(texts(store) == ["memory"])
        #expect(store.trouble == nil)
    }
}
