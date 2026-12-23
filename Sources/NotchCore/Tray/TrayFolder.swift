import Foundation

/// The tray's own folder, and the only code of the tray that moves or deletes a file.
///
/// The rule: a file is deleted, or moved to the Trash, only when, with links and `..` resolved, it
/// sits directly in the folder of copies or in the staging folder, and neither of those nor the root
/// is a link.
public struct TrayFolder: Equatable, Sendable {
    public let root: URL
    /// Owned copies go to the user's Trash instead of being deleted. Off for tests, which must not touch the Trash.
    private let usesTrash: Bool

    public init(root: URL, usesTrash: Bool = false) {
        self.root = root
        self.usesTrash = usesTrash
    }

    var files: URL { root.appending(path: "Files", directoryHint: .isDirectory) }
    var incoming: URL { root.appending(path: "Incoming", directoryHint: .isDirectory) }
    var manifest: URL { root.appending(path: "tray.json") }
    var damagedManifest: URL { root.appending(path: "tray-damaged.json") }

    /// Deletes an owned copy, or moves it to the Trash when `usesTrash`. False, and the file stays where
    /// it is, for anything else, and when the Trash refuses: nothing is deleted instead.
    @discardableResult
    public func delete(_ url: URL) -> Bool {
        remove(url, directlyIn: files, toTrash: usesTrash)
    }

    /// A new empty folder for one drop's promised files.
    public func makeStaging() throws -> URL {
        let staging = incoming.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try makeFolder(incoming)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        return staging
    }

    /// Moves a received file out of staging, under a name no other copy has. Nil, and nothing moves,
    /// for a file that is not in a staging folder.
    public func adopt(_ received: URL) -> URL? {
        guard !Self.isLink(received), let path = Self.canonicalPath(received),
            let staging = ownPath(incoming),
            Self.parent(Self.parent(path)) == staging,
            (try? makeFolder(files)) != nil
        else { return nil }
        let name = received.lastPathComponent as NSString
        let suffix = name.pathExtension.isEmpty ? "" : ".\(name.pathExtension)"
        for number in 1...1000 {
            let candidate = files.appending(
                path: number == 1 ? name as String : "\(name.deletingPathExtension) \(number)\(suffix)")
            // Fails, rather than replaces, when the name is taken.
            if (try? FileManager.default.moveItem(atPath: path, toPath: candidate.path)) != nil {
                return candidate
            }
        }
        return nil
    }

    /// Removes a staging folder that its promises left empty. Never removes a file.
    public func closeStaging(_ staging: URL) {
        guard !Self.isLink(staging), let path = Self.canonicalPath(staging), let own = ownPath(incoming),
            Self.parent(path) == own
        else { return }
        // Fails while anything is in it.
        rmdir(path)
    }

    /// Removes a staging folder and whatever a failed or cancelled promise left in it.
    public func discardStaging(_ staging: URL) {
        remove(staging, directlyIn: incoming)
    }

    /// What an earlier run did not finish receiving.
    public func clearStaging() {
        guard let folder = ownPath(incoming),
            let names = try? FileManager.default.contentsOfDirectory(atPath: folder)
        else { return }
        // Removing a link removes the link, never what it leads to.
        for name in names { try? FileManager.default.removeItem(atPath: "\(folder)/\(name)") }
    }

    /// `path` with every link and `..` resolved in the order the file system would. Nil when
    /// nothing is there. `URL.standardized` would drop `..` before following the link in front of it.
    static func canonicalPath(_ url: URL) -> String? {
        guard let resolved = realpath(url.path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private static func isLink(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFLNK
    }

    private static func parent(_ path: String) -> String {
        (path as NSString).deletingLastPathComponent
    }

    /// The resolved path of one of this folder's two subfolders, or nil if it, or the root, is a link.
    private func ownPath(_ folder: URL) -> String? {
        guard !Self.isLink(root), !Self.isLink(folder) else { return nil }
        return Self.canonicalPath(folder)
    }

    private func makeFolder(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard ownPath(folder) != nil else { throw CocoaError(.fileWriteNoPermission) }
    }

    @discardableResult
    private func remove(_ url: URL, directlyIn folder: URL, toTrash: Bool = false) -> Bool {
        guard !Self.isLink(url), let path = Self.canonicalPath(url), let own = ownPath(folder),
            Self.parent(path) == own
        else { return false }
        if toTrash {
            return (try? FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)) != nil
        }
        return (try? FileManager.default.removeItem(atPath: path)) != nil
    }
}
