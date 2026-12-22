import Foundation
import NotchCore
import QuickLookThumbnailing

/// The file work that can be slow, such as on a network volume. All of it runs off the main actor.
nonisolated enum TrayWork {
    @concurrent static func items(for urls: [URL], addedAt: Date) async -> [TrayItem] {
        urls.compactMap { try? TrayBookmark.item(for: $0, isOwnedCopy: false, addedAt: addedAt) }
    }

    @concurrent static func resolve(_ item: TrayItem) async -> TrayResolution {
        TrayBookmark.resolve(item)
    }

    /// The Quick Look picture of a file, or its icon.
    @concurrent static func thumbnail(path: String, side: CGFloat) async -> CGImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: URL(fileURLWithPath: path), size: CGSize(width: side, height: side), scale: 2,
            representationTypes: .all)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }
}
