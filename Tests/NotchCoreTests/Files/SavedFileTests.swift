import Foundation
import Testing
@testable import NotchCore

struct SavedFileTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "saved-\(UUID().uuidString)")
    private var file: URL { folder.appending(path: "value.json") }

    private func names() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    @Test func noFileLoadsNothingAndSaysNothing() {
        var saved = SavedFile<[Int]>(url: file)
        let loaded = saved.load()
        #expect(loaded == nil)
        #expect(saved.trouble == nil)
    }

    @Test func savesAndLoadsTheValueCreatingTheFolder() {
        var saved = SavedFile<[Int]>(url: file)
        saved.save([1, 2])
        #expect(saved.trouble == nil)
        var reopened = SavedFile<[Int]>(url: file)
        let loaded = reopened.load()
        #expect(loaded == [1, 2])
    }

    @Test func withoutAFileNothingIsWrittenOrSaidWrong() {
        var saved = SavedFile<[Int]>(url: nil)
        saved.save([1])
        let loaded = saved.load()
        #expect(loaded == nil)
        #expect(saved.trouble == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func setsADamagedFileAsideAndNeverOverwritesOneSetAside() throws {
        try write("first damage")
        var saved = SavedFile<[Int]>(url: file)
        let first = saved.load()
        #expect(first == nil)
        #expect(saved.trouble == .setAside)
        saved.save([3])
        try write("second damage")
        var again = SavedFile<[Int]>(url: file)
        let second = again.load()
        #expect(second == nil)
        #expect(again.trouble == .setAside)
        #expect(names() == ["value.damaged-2.json", "value.damaged.json"])
        let kept = try String(contentsOf: folder.appending(path: "value.damaged.json"), encoding: .utf8)
        #expect(kept == "first damage")
    }

    @Test func thatAFileWasSetAsideIsSaidOnce() throws {
        try write("damage")
        var saved = SavedFile<[Int]>(url: file)
        _ = saved.load()
        saved.forgetSetAside()
        #expect(saved.trouble == nil)
    }

    @Test func anUnreadableFolderIsLeftAloneAndNothingIsSaved() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        var saved = SavedFile<[Int]>(url: file)
        let loaded = saved.load()
        #expect(loaded == nil)
        #expect(saved.trouble == .unreadable)
        saved.save([1])
        #expect(saved.trouble == .unreadable)
        #expect(names() == ["value.json"])
    }

    @Test func saysWhenAValueCouldNotBeSavedUntilASaveWorks() throws {
        // A file where the folder should be.
        try Data().write(to: folder)
        var saved = SavedFile<[Int]>(url: file)
        saved.save([1])
        #expect(saved.trouble == .notSaved)
        try FileManager.default.removeItem(at: folder)
        saved.save([2])
        #expect(saved.trouble == nil)
    }
}
