import Foundation
import Testing
@testable import NotchCore

struct TrayStoreTests {
    private func store(_ box: TraySandbox) -> TrayStore {
        var store = TrayStore(folder: box.folder)
        store.load()
        return store
    }

    @Test func keepsItemsBetweenLaunches() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        var first = store(box)
        let result = first.add([try box.item(try box.write("home/a.txt"))])
        #expect(result == TrayStore.AddResult(added: 1, overflow: 0))
        #expect(store(box).items == first.items)
        #expect(first.items.map(\.name) == ["a.txt"])
    }

    @Test func ignoresDuplicatesByResolvedPath() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let file = try box.write("home/a.txt")
        let link = try box.link("shortcut", to: box.home)
        var tray = store(box)
        tray.add([try box.item(file)])
        let again = tray.add([
            try box.item(link.appending(path: "a.txt")),
            try box.item(URL(fileURLWithPath: box.home.path + "/../home/a.txt")),
        ])
        #expect(again == TrayStore.AddResult(added: 0, overflow: 0))
        #expect(tray.items.count == 1)
    }

    @Test func takesWhatFitsAndKeepsWhatWasThere() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        var tray = store(box)
        let items = try (0..<52).map { try box.item(try box.write("home/\($0).txt")) }
        tray.add(Array(items[0..<49]))
        let result = tray.add(Array(items[49...]))
        #expect(result == TrayStore.AddResult(added: 1, overflow: 2))
        #expect(tray.items == Array(items[0..<50]))
        #expect(tray.isFull)
    }

    @Test func deletesTheCopyThatDidNotFit() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        var tray = store(box)
        tray.add(try (0..<50).map { try box.item(try box.write("home/\($0).txt")) })
        let copy = try box.write("Tray/Files/late.txt")
        tray.add([try box.item(copy, owned: true)])
        #expect(!box.exists(copy))
    }

    @Test func removingNeverTouchesTheUsersFile() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let file = try box.write("home/a.txt")
        var tray = store(box)
        tray.add([try box.item(file)])
        tray.remove(tray.items[0].id)
        #expect(tray.items.isEmpty)
        #expect(box.exists(file))
    }

    @Test func removingAnOwnedCopyDeletesIt() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let copy = try box.write("Tray/Files/a.txt")
        var tray = store(box)
        tray.add([try box.item(copy, owned: true)])
        tray.remove(tray.items[0].id)
        #expect(!box.exists(copy))
    }

    @Test func clearingTouchesOnlyOwnedCopiesAndOnlyOnceUndoIsOver() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        let copy = try box.write("Tray/Files/b.txt")
        var tray = store(box)
        tray.add([try box.item(original), try box.item(copy, owned: true)])
        tray.clear()
        #expect(tray.items.isEmpty && tray.canUndo)
        #expect(box.exists(copy))
        tray.commitClear()
        #expect(!tray.canUndo)
        #expect(!box.exists(copy))
        #expect(box.exists(original))
    }

    @Test func aManifestThatCallsAnOutsideFileOwnedDeletesNothing() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        var tray = store(box)
        tray.add([try box.item(original, owned: true)])
        tray.clear()
        tray.commitClear()
        #expect(box.exists(original))
    }

    @Test func aCopyTheUserMovedOutIsNeverDeleted() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let copy = try box.write("Tray/Files/a.txt")
        var tray = store(box)
        tray.add([try box.item(copy, owned: true)])
        let moved = box.home.appending(path: "a.txt")
        try FileManager.default.moveItem(at: copy, to: moved)
        tray.apply(tray.items.map { TrayBookmark.resolve($0) })
        #expect(tray.items[0].path.hasSuffix("/home/a.txt"))
        tray.remove(tray.items[0].id)
        #expect(box.exists(moved))
    }

    @Test func undoBringsEverythingBackAroundNewDrops() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let a = try box.item(try box.write("home/a.txt"))
        let b = try box.item(try box.write("home/b.txt"))
        var tray = store(box)
        tray.add([a])
        tray.clear()
        tray.add([b])
        tray.clear()
        tray.add([try box.item(try box.write("home/c.txt"))])
        tray.undoClear()
        #expect(tray.items.map(\.name) == ["a.txt", "b.txt", "c.txt"])
        #expect(!tray.canUndo)
    }

    @Test func aClearedCopyDroppedBackStaysOwnedAndIsNotDeleted() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let copy = try box.write("Tray/Files/a.txt")
        var tray = store(box)
        tray.add([try box.item(copy, owned: true)])
        tray.clear()
        tray.add([try box.item(copy)])
        tray.commitClear()
        #expect(box.exists(copy))
        #expect(tray.items.map(\.isOwnedCopy) == [true])
    }

    @Test func aCopyInUseOutlivesTheClear() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let copy = try box.write("Tray/Files/a.txt")
        var tray = store(box)
        tray.add([try box.item(copy, owned: true)])
        let inUse = [tray.items[0].path]
        tray.clear()
        tray.commitClear(keeping: inUse)
        #expect(box.exists(copy))
        tray.purge()
        #expect(!box.exists(copy))
    }

    @Test func aClearThatOutlivedTheAppIsFinishedAtLaunch() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        let copy = try box.write("Tray/Files/b.txt")
        let staging = try box.folder.makeStaging()
        var tray = store(box)
        tray.add([try box.item(original), try box.item(copy, owned: true)])
        tray.clear()
        let next = store(box)
        #expect(next.items.isEmpty && !next.canUndo)
        #expect(!box.exists(copy))
        #expect(!box.exists(staging))
        #expect(box.exists(original))
    }

    @Test func aDamagedFileGivesAnEmptyTrayAndOneBackup() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let copy = try box.write("Tray/Files/a.txt")
        try box.write("Tray/tray.json", "first damage")
        #expect(store(box).items.isEmpty)
        try box.write("Tray/tray.json", "second damage")
        var tray = store(box)
        #expect(tray.items.isEmpty)
        let backup = try String(contentsOf: box.root.appending(path: "tray-damaged.json"), encoding: .utf8)
        #expect(backup == "second damage")
        // What the damaged file listed may still be wanted.
        #expect(box.exists(copy))
        tray.add([try box.item(try box.write("home/b.txt"))])
        #expect(store(box).items.count == 1)
        let names = try FileManager.default.contentsOfDirectory(atPath: box.root.path).sorted()
        #expect(names == ["Files", "tray-damaged.json", "tray.json"])
    }

    @Test func aFileThatCannotBeReadIsNotOverwritten() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        // A folder where the file should be cannot be read, and is not damage to set aside.
        try box.write("Tray/tray.json/precious", "x")
        var tray = store(box)
        tray.add([try box.item(try box.write("home/a.txt"))])
        #expect(tray.items.count == 1)
        #expect(box.exists(box.root.appending(path: "tray.json/precious")))
    }

    @Test func worksInMemoryWithoutAFolder() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        var tray = TrayStore(folder: nil)
        tray.load()
        tray.add([try box.item(try box.write("home/a.txt"))])
        tray.clear()
        tray.commitClear()
        #expect(tray.items.isEmpty)
    }

    @Test func marksADeletedFileMissingUntilItReturns() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let file = try box.write("home/a.txt")
        var tray = store(box)
        tray.add([try box.item(file)])
        try FileManager.default.removeItem(at: file)
        tray.apply(tray.items.map { TrayBookmark.resolve($0) })
        #expect(tray.missing == [tray.items[0].id])
        #expect(tray.items[0].name == "a.txt")
        #expect(tray.presentPaths.isEmpty)
        try box.write("home/a.txt")
        tray.apply(tray.items.map { TrayBookmark.resolve($0) })
        #expect(tray.missing.isEmpty)
    }

    @Test func followsARename() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let file = try box.write("home/a.txt")
        var tray = store(box)
        tray.add([try box.item(file)])
        try FileManager.default.moveItem(at: file, to: box.home.appending(path: "b.txt"))
        tray.apply(tray.items.map { TrayBookmark.resolve($0) })
        #expect(tray.items.map(\.name) == ["b.txt"])
        #expect(tray.missing.isEmpty)
    }

    @Test func aFileMovedToATrashIsMissing() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let file = try box.write("home/a.txt")
        var tray = store(box)
        tray.add([try box.item(file)])
        try FileManager.default.createDirectory(
            at: box.home.appending(path: ".Trash"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: file, to: box.home.appending(path: ".Trash/a.txt"))
        tray.apply(tray.items.map { TrayBookmark.resolve($0) })
        #expect(tray.missing.count == 1)
        #expect(tray.items[0].path.hasSuffix("/home/a.txt"))
    }

    @Test func aBookmarkThatCannotBeResolvedIsMissing() {
        let item = TrayItem(
            id: UUID(), bookmark: Data("nonsense".utf8), name: "a", path: "/nowhere/a",
            addedAt: Date(timeIntervalSince1970: 0), isOwnedCopy: false)
        let resolution = TrayBookmark.resolve(item)
        #expect(resolution.isMissing)
        #expect(resolution.path == "/nowhere/a")
    }
}
