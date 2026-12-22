import Foundation
import Testing

@testable import NotchCore

struct PrayerSoundFileTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "prayer-sound-\(UUID().uuidString)")

    private func file(_ name: String, in folder: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data([0]).write(to: url)
        return url
    }

    @Test func findsAFileThatWasMoved() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try file("a.mp3", in: folder)
        let bookmark = try url.bookmarkData()
        try FileManager.default.moveItem(at: url, to: folder.appending(path: "b.mp3"))
        #expect(PrayerSoundFile.url(for: bookmark)?.lastPathComponent == "b.mp3")
    }

    @Test func givesNothingForAFileThatIsGoneOrInTheTrash() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try file("a.mp3", in: folder)
        let bookmark = try url.bookmarkData()
        try FileManager.default.createDirectory(
            at: folder.appending(path: ".Trash"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url, to: folder.appending(path: ".Trash/a.mp3"))
        #expect(PrayerSoundFile.url(for: bookmark) == nil)
        try FileManager.default.removeItem(at: folder)
        #expect(PrayerSoundFile.url(for: bookmark) == nil)
        #expect(PrayerSoundFile.url(for: Data([1, 2, 3])) == nil)
    }
}
