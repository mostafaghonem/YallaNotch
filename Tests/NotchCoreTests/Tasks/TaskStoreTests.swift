import Foundation
import Testing
@testable import NotchCore

struct TaskStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "tasks-\(UUID().uuidString)")
    private var file: URL { folder.appending(path: "tasks.json") }
    private let now = cairoAt(22, 10)

    private func opened(_ url: URL? = nil) -> TaskStore {
        var store = TaskStore(file: url ?? file)
        store.load(now: now, calendar: taskCairo)
        return store
    }

    private func saved() -> [String] {
        titles(opened().plan.items)
    }

    private func names() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private let a = makeTask("A", day: 22, from: (10, 0), to: (11, 0))
    private let b = makeTask("B", day: 22, from: (11, 0), to: (12, 0))

    @Test func writesNothingUntilSomethingChanges() {
        let store = opened()
        #expect(store.plan.items.isEmpty)
        #expect(store.trouble == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func keepsEveryChange() {
        var store = opened()
        store.put(a)
        store.put(b)
        var renamed = a
        renamed.title = "A2"
        store.put(renamed)
        store.setDone(b.id, true)
        #expect(saved() == ["A2", "B"])
        #expect(opened().plan.items.last?.isDone == true)
        store.remove(a.id)
        #expect(saved() == ["B"])
    }

    @Test func undoPutsBackWhatWasDeletedWhereItWas() {
        var store = opened()
        let c = makeTask("C", day: 22, from: (12, 0), to: (13, 0))
        [a, b, c].forEach { store.put($0) }
        store.remove(a.id)
        store.remove(c.id)
        #expect(store.canUndo)
        store.undo()
        #expect(titles(store.plan.items) == ["A", "B", "C"])
        #expect(!store.canUndo)
        #expect(saved() == ["A", "B", "C"])
    }

    @Test func committingEndsTheChanceToUndo() {
        var store = opened()
        store.put(a)
        store.remove(a.id)
        store.commitRemovals()
        store.undo()
        #expect(store.plan.items.isEmpty)
    }

    @Test func dropsOldDoneTasksWhenLoadingAndAtANewDay() {
        var store = opened()
        store.put(makeTask("Old done", day: 21, from: (9, 0), to: (10, 0), done: true))
        store.put(makeTask("Old open", day: 21, from: (9, 0), to: (10, 0)))
        store.put(makeTask("Done today", day: 22, from: (9, 0), to: (10, 0), done: true))
        #expect(saved() == ["Old open", "Done today"])
        store.dropOldDone(now: cairoAt(23, 0), calendar: taskCairo)
        #expect(titles(store.plan.items) == ["Old open"])
    }

    @Test func setsADamagedFileAsideAndNeverOverwritesOneSetAside() throws {
        try write("first damage")
        var store = opened()
        #expect(store.trouble == .setAside)
        store.put(a)
        #expect(saved() == ["A"])
        try write("second damage")
        #expect(opened().trouble == .setAside)
        #expect(names() == ["tasks.damaged-2.json", "tasks.damaged.json"])
        let first = try String(contentsOf: folder.appending(path: "tasks.damaged.json"), encoding: .utf8)
        #expect(first == "first damage")
    }

    @Test func thatAFileWasSetAsideIsSaidOnce() throws {
        try write("damage")
        var store = opened()
        store.forgetSetAside()
        #expect(store.trouble == nil)
        try FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        var unreadable = opened()
        unreadable.forgetSetAside()
        #expect(unreadable.trouble == .unreadable)
    }

    @Test func aTimeOutsideTheDayIsDamage() throws {
        try write(#"{"items":[{"id":"\#(UUID().uuidString)","title":"x","day":{"year":2026,"month":12,"day":22},"from":{"hour":25,"minute":0},"to":{"hour":1,"minute":0},"isDone":false}]}"#)
        #expect(opened().trouble == .setAside)
    }

    /// A folder where the file should be cannot be read, and must be left as it is.
    @Test func doesNotOverwriteWhatItCannotRead() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        var store = opened()
        #expect(store.trouble == .unreadable)
        store.put(a)
        #expect(titles(store.plan.items) == ["A"])
        #expect(names() == ["tasks.json"])
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }

    /// An atomic write would replace a file that may not even be read.
    @Test(.enabled(if: getuid() != 0, "root reads everything"))
    func doesNotReplaceAFileItHasNoPermissionToRead() throws {
        try write("the user's tasks")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }
        var store = opened()
        #expect(store.trouble == .unreadable)
        store.put(a)
        store.forgetSetAside()
        #expect(store.trouble == .unreadable)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        #expect(try Data(contentsOf: file) == Data("the user's tasks".utf8))
        #expect(names() == ["tasks.json"])
    }

    @Test func saysWhenAChangeCouldNotBeSaved() throws {
        // A file where the folder should be.
        try Data().write(to: folder)
        var store = TaskStore(file: file)
        store.put(a)
        #expect(store.trouble == .notSaved)
        try FileManager.default.removeItem(at: folder)
        store.put(b)
        #expect(store.trouble == nil)
    }

    @Test func retriesASaveThatFailedWhenTheFileCanBeWritten() throws {
        // A file where the folder should be.
        try Data().write(to: folder)
        var store = TaskStore(file: file)
        store.put(a)
        #expect(store.trouble == .notSaved)
        try FileManager.default.removeItem(at: folder)
        store.retrySave()
        #expect(store.trouble == nil)
        #expect(saved() == ["A"])
    }

    @Test func aRetryWithNoTroubleWritesNothing() throws {
        var store = opened()
        store.put(a)
        try FileManager.default.removeItem(at: file)
        store.retrySave()
        #expect(store.trouble == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    /// A file that cannot be read is left alone, retry or no retry.
    @Test func aRetryLeavesAnUnreadableFileAlone() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        var store = opened()
        #expect(store.trouble == .unreadable)
        store.retrySave()
        #expect(store.trouble == .unreadable)
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }

    @Test func withoutAFileItKeepsTasksInMemory() {
        var store = TaskStore(file: nil)
        store.load(now: now, calendar: taskCairo)
        store.put(a)
        #expect(titles(store.plan.items) == ["A"])
        #expect(store.trouble == nil)
    }
}
