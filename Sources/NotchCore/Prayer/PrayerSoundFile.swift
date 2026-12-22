import Foundation

/// The user's own sound, kept as a bookmark so that it is found again when renamed or moved.
public enum PrayerSoundFile {
    /// Where the file is now, or nil when it is gone. A file in the Trash is gone. Never mounts a
    /// volume or shows a dialog, but can be slow, so call it off the main actor.
    public static func url(for bookmark: Data) -> URL? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
            relativeTo: nil, bookmarkDataIsStale: &isStale),
            FileManager.default.fileExists(atPath: url.path),
            !url.pathComponents.contains(where: { $0 == ".Trash" || $0 == ".Trashes" })
        else { return nil }
        return url
    }
}
