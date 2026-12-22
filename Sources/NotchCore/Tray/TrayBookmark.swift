import Foundation

/// What became of an item since it was last looked at.
public struct TrayResolution: Equatable, Sendable {
    public let id: UUID
    public let bookmark: Data
    public let name: String
    public let path: String
    public let isMissing: Bool

    public init(id: UUID, bookmark: Data, name: String, path: String, isMissing: Bool) {
        self.id = id
        self.bookmark = bookmark
        self.name = name
        self.path = path
        self.isMissing = isMissing
    }
}

/// The app is not sandboxed, so plain bookmarks follow a file that is renamed or moved.
public enum TrayBookmark {
    /// Throws when there is nothing at `url`.
    public static func item(for url: URL, isOwnedCopy: Bool, addedAt: Date) throws -> TrayItem {
        // A drag may name a file by its reference number rather than its path.
        let url = (url as NSURL).filePathURL ?? url
        return TrayItem(
            id: UUID(), bookmark: try url.bookmarkData(), name: url.lastPathComponent,
            path: resolvedPath(url), addedAt: addedAt, isOwnedCopy: isOwnedCopy)
    }

    /// Never mounts a volume or shows a dialog. It can still be slow, so call it off the main actor.
    public static func resolve(_ item: TrayItem) -> TrayResolution {
        let missing = TrayResolution(
            id: item.id, bookmark: item.bookmark, name: item.name, path: item.path, isMissing: true)
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: item.bookmark, options: [.withoutUI, .withoutMounting],
            relativeTo: nil, bookmarkDataIsStale: &isStale),
            FileManager.default.fileExists(atPath: url.path)
        else { return missing }
        let path = resolvedPath(url)
        // A bookmark follows a file into the Trash, which to the user is deleting it.
        guard !isInTrash(path) || isInTrash(item.path) else { return missing }
        let bookmark = isStale ? (try? url.bookmarkData()) ?? item.bookmark : item.bookmark
        return TrayResolution(
            id: item.id, bookmark: bookmark, name: url.lastPathComponent, path: path, isMissing: false)
    }

    static func resolvedPath(_ url: URL) -> String {
        TrayFolder.canonicalPath(url) ?? url.standardizedFileURL.path
    }

    private static func isInTrash(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0 == ".Trash" || $0 == ".Trashes" }
    }
}
