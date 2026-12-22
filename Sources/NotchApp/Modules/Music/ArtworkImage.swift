import Foundation
import ImageIO
import NotchCore

/// Decodes artwork off the main thread, no larger than it is ever shown.
enum ArtworkImage {
    /// The shorter side comes out `side` pixels long, unless the picture is smaller.
    @concurrent
    nonisolated static func decode(_ data: Data, filling side: Int) async -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let longest = ArtworkSize.longestSide(
            width: properties?[kCGImagePropertyPixelWidth] as? Int ?? 0,
            height: properties?[kCGImagePropertyPixelHeight] as? Int ?? 0, filling: side)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longest,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
