import CoreGraphics
import Foundation
import ImageIO

/// The small picture of a copied picture, made by ImageIO without decoding the whole of it, and off
/// the main thread.
public enum ClipboardThumbnail {
    /// At most `maxPixel` wide and high, in the picture's own proportions and the right way up. Nil
    /// when there is no picture that can be decoded.
    @concurrent
    public static func make(for content: ClipboardItem, maxPixel: Int) async -> CGImage? {
        for entry in content.entries where ClipboardEntry.pictureTypes.contains(entry.type) {
            let options = [kCGImageSourceShouldCache: false] as CFDictionary
            guard !Task.isCancelled, let source = CGImageSourceCreateWithData(entry.data as CFData, options),
                let image = CGImageSourceCreateThumbnailAtIndex(
                    source, 0,
                    [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceShouldCacheImmediately: true,
                        kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                    ] as CFDictionary)
            else { continue }
            return image
        }
        return nil
    }
}
