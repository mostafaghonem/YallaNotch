import Foundation
@testable import NotchCore

/// A temporary folder that stands for the whole world of one test: the tray's folder and the user's files.
/// Nothing outside it is touched.
struct TraySandbox {
    let base: URL
    /// The tray's storage folder.
    var root: URL { base.appending(path: "Tray", directoryHint: .isDirectory) }
    /// Where the user's own files are.
    var home: URL { base.appending(path: "home", directoryHint: .isDirectory) }
    var folder: TrayFolder { TrayFolder(root: root) }

    init() throws {
        base = FileManager.default.temporaryDirectory.appending(path: "tray-\(UUID().uuidString)")
        for url in [base, base.appending(path: "Tray/Files"), base.appending(path: "home")] {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    func remove() { try? FileManager.default.removeItem(at: base) }

    @discardableResult
    func write(_ path: String, _ text: String = "data") throws -> URL {
        let url = base.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }

    func link(_ path: String, to destination: URL) throws -> URL {
        let url = base.appending(path: path)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: destination)
        return url
    }

    func exists(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
    }

    /// An item for a file of this sandbox, as a drop would make it.
    func item(_ url: URL, owned: Bool = false, at date: Date = Date(timeIntervalSince1970: 0)) throws -> TrayItem {
        try TrayBookmark.item(for: url, isOwnedCopy: owned, addedAt: date)
    }
}
