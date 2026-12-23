import Foundation
import Testing
@testable import NotchCore

/// The only code that deletes anything.
struct TrayFolderTests {
    @Test func deletesAnOwnedCopyInItsFolder() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let copy = try box.write("Tray/Files/a.txt")
        #expect(box.folder.delete(copy))
        #expect(!box.exists(copy))
    }

    @Test func deletesAFolderCopyWithoutFollowingLinksInIt() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/keep.txt")
        try box.write("Tray/Files/bundle.app/inside")
        _ = try box.link("Tray/Files/bundle.app/link", to: original)
        #expect(box.folder.delete(box.root.appending(path: "Files/bundle.app")))
        #expect(box.exists(original))
    }

    @Test func refusesAFileOutside() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        #expect(!box.folder.delete(original))
        #expect(box.exists(original))
    }

    @Test func refusesAPathThatClimbsOut() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        let sneaky = URL(fileURLWithPath: box.root.path + "/Files/../../home/a.txt")
        #expect(!box.folder.delete(sneaky))
        #expect(box.exists(original))
    }

    @Test func refusesThroughALinkedParent() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        _ = try box.link("Tray/Files/door", to: box.home)
        #expect(!box.folder.delete(box.root.appending(path: "Files/door/a.txt")))
        #expect(box.exists(original))
    }

    /// `..` after a link means the parent of where the link leads, not of the link.
    @Test func resolvesLinksBeforeDotDot() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        try box.write("Tray/Files/a.txt")
        try FileManager.default.createDirectory(
            at: box.home.appending(path: "sub"), withIntermediateDirectories: true)
        _ = try box.link("Tray/Files/door", to: box.home.appending(path: "sub"))
        #expect(!box.folder.delete(URL(fileURLWithPath: box.root.path + "/Files/door/../a.txt")))
        #expect(box.exists(original))
    }

    @Test func refusesALinkInItsFolderThatLeadsOut() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        let link = try box.link("Tray/Files/a.txt", to: original)
        #expect(!box.folder.delete(link))
        #expect(box.exists(original))
        #expect(box.exists(link))
    }

    @Test func refusesALinkOutsideThatLeadsIn() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let copy = try box.write("Tray/Files/a.txt")
        let link = try box.link("home/shortcut", to: copy)
        #expect(!box.folder.delete(link))
        #expect(box.exists(link))
        #expect(box.exists(copy))
    }

    @Test func refusesWhenTheFilesFolderIsItselfALink() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        try FileManager.default.removeItem(at: box.root.appending(path: "Files"))
        _ = try box.link("Tray/Files", to: box.home)
        #expect(!box.folder.delete(box.root.appending(path: "Files/a.txt")))
        #expect(!box.folder.delete(original))
        #expect(box.exists(original))
    }

    @Test func refusesWhenTheTrayFolderIsItselfALink() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/Files/a.txt")
        try FileManager.default.removeItem(at: box.root)
        _ = try box.link("Tray", to: box.home)
        #expect(!box.folder.delete(box.root.appending(path: "Files/a.txt")))
        #expect(box.exists(original))
    }

    @Test func refusesTheFoldersThemselvesAndSiblings() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let sibling = try box.write("Tray/Files-other/a.txt")
        let manifest = try box.write("Tray/tray.json")
        let nested = try box.write("Tray/Files/dir/a.txt")
        for url in [box.root, box.root.appending(path: "Files"), sibling, manifest, nested] {
            #expect(!box.folder.delete(url))
            #expect(box.exists(url))
        }
    }

    /// Only refusals: each returns before the Trash is reached, so nothing leaves the sandbox.
    @Test func trashModeRefusesWhatTheDefaultRefuses() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let trashing = TrayFolder(root: box.root, usesTrash: true)
        let original = try box.write("home/a.txt")
        #expect(!trashing.delete(original))
        #expect(box.exists(original))
        let link = try box.link("Tray/Files/a.txt", to: original)
        #expect(!trashing.delete(link))
        #expect(box.exists(original))
        #expect(box.exists(link))
    }

    @Test func adoptsAReceivedFileUnderAUniqueName() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        var names: [String] = []
        for _ in 0..<3 {
            let staging = try box.folder.makeStaging()
            let received = staging.appending(path: "photo.jpg")
            try Data("x".utf8).write(to: received)
            names.append(try #require(box.folder.adopt(received)).lastPathComponent)
        }
        #expect(names == ["photo.jpg", "photo 2.jpg", "photo 3.jpg"])
    }

    @Test func neverMovesAFileThatWasNotReceivedIntoStaging() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        let staging = try box.folder.makeStaging()
        let link = staging.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: original)
        #expect(box.folder.adopt(original) == nil)
        #expect(box.folder.adopt(link) == nil)
        #expect(box.exists(original))
    }

    @Test func discardingStagingLeavesNothingBehind() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let staging = try box.folder.makeStaging()
        try Data("half".utf8).write(to: staging.appending(path: "partial"))
        box.folder.discardStaging(staging)
        #expect(!box.exists(staging))
    }

    @Test func closingStagingNeverRemovesAFile() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let full = try box.folder.makeStaging()
        try Data("x".utf8).write(to: full.appending(path: "a"))
        let empty = try box.folder.makeStaging()
        box.folder.closeStaging(full)
        box.folder.closeStaging(empty)
        #expect(box.exists(full.appending(path: "a")))
        #expect(!box.exists(empty))
    }

    @Test func discardsOnlyStaging() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        box.folder.discardStaging(box.home)
        #expect(box.exists(original))
    }

    @Test func clearsLeftoverStaging() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let staging = try box.folder.makeStaging()
        box.folder.clearStaging()
        #expect(!box.exists(staging))
    }

    @Test func clearingStagingNeverFollowsALinkedStagingFolder() throws {
        let box = try TraySandbox()
        defer { box.remove() }
        let original = try box.write("home/a.txt")
        _ = try box.link("Tray/Incoming", to: box.home)
        box.folder.clearStaging()
        #expect(box.exists(original))
        #expect(throws: (any Error).self) { try box.folder.makeStaging() }
    }
}
