import Foundation
import ImageIO

/// What of a copy the history asks for, and what of that it keeps. An app produces a type only when
/// asked for it, and some produce large ones: a picture beside a sentence, or an uncompressed TIFF
/// of the whole screen.
enum ClipboardContents {
    /// In the order an entry's text is taken from them.
    static let textTypes = ["public.utf8-plain-text", "NSStringPboardType", "public.utf16-plain-text", "public.url"]
    /// What else is kept with a text, so that it pastes as it was.
    static let richTypes = ["public.url-name", "public.html", "public.rtf", "com.apple.flat-rtfd"]
    /// One of them is asked for, the first there is.
    static let pictureTypes = ["public.png", "public.jpeg", "public.heic", "public.tiff"]
    /// A larger picture beside a text is left out.
    static let largestPictureBesideText = 1024 * 1024
    /// A larger TIFF is not taken at all. A smaller one is made into a PNG.
    static let largestTIFF = 200 * 1024 * 1024

    private static let png = "public.png"
    private static let tiff = "public.tiff"

    /// Asks `data` for the text types, the rich ones and one picture, and for nothing else. With
    /// `wantsWhole`, for a link that may be cleaned away, the rest is asked for too: the reading is
    /// whole when every type was given and all of it is small enough to be put back. When it is not,
    /// the rest is left out. Nil when nothing was given.
    static func read(_ types: [String], wantsWhole: Bool, data: (String) -> Data?) -> ClipboardReading? {
        var given: [String: Data] = [:]
        var size = 0
        func ask(_ type: String) -> Data? {
            guard types.contains(type), let bytes = data(type) else { return nil }
            given[type] = bytes
            size += bytes.count
            return bytes
        }
        for type in textTypes + richTypes {
            _ = ask(type)
        }
        for type in pictureTypes {
            guard let bytes = ask(type) else { continue }
            if type == tiff, bytes.count > largestTIFF { given[type] = nil }
            break
        }
        var isWhole = false
        if wantsWhole {
            let listed = Set(given.keys)
            isWhole = true
            for type in types where given[type] == nil {
                guard size <= ClipboardWatcher.largestOriginal, ask(type) != nil else {
                    isWhole = false
                    break
                }
            }
            isWhole = isWhole && size <= ClipboardWatcher.largestOriginal
            if !isWhole {
                given = given.filter { listed.contains($0.key) }
            }
        }
        // In the order the item had them.
        let entries = types.compactMap { type in given[type].map { ClipboardItem.Entry(type: type, data: $0) } }
        guard !entries.isEmpty else { return nil }
        return ClipboardReading(item: ClipboardItem(entries: entries), isWhole: isWhole)
    }

    /// The entry made of what was read, off the main thread: a TIFF becomes a PNG, and what does
    /// not fit is left out. Text decides what the copy is, unless `pictureDecides`. Nil when there
    /// is nothing to keep, or the text, or the picture of a copy without text, is too large.
    @concurrent
    static func entry(of read: ClipboardItem, at date: Date) async -> ClipboardEntry? {
        ClipboardEntry(content: kept(of: read), copiedAt: date)
    }

    private static func kept(of read: ClipboardItem) -> ClipboardItem {
        var entries = read.entries
        var picture = pictureTypes.lazy.compactMap { type in entries.firstIndex { $0.type == type } }.first
        if let index = picture, entries[index].type == tiff, let smaller = pngData(fromTIFF: entries[index].data),
            smaller.count <= CopyFilter.longestEntry
        {
            entries[index] = .init(type: png, data: smaller)
        }

        var texts = textTypes.compactMap { type in entries.firstIndex { $0.type == type } }
        let others = entries.indices.filter { !texts.contains($0) && $0 != picture }
        let hasText = ClipboardEntry.hasText(in: read) && !ClipboardEntry.pictureDecides(in: read)
        // Beside a picture that decides, the address goes before its other forms: without it the
        // copy would be read as a link again.
        if !hasText, let url = texts.firstIndex(where: { entries[$0].type == "public.url" }) {
            texts.insert(texts.remove(at: url), at: 0)
        }
        // What makes the copy what it is goes first, and must fit.
        guard let essential = hasText ? texts.first : picture,
            entries[essential].data.count <= CopyFilter.longestEntry
        else { return ClipboardItem(entries: []) }
        if hasText, let index = picture, entries[index].data.count > largestPictureBesideText {
            picture = nil
        }
        let inTurn =
            hasText
            ? texts + others + (picture.map { [$0] } ?? [])
            : (picture.map { [$0] } ?? []) + others + texts

        var taken: Set<Int> = []
        var size = 0
        for index in inTurn where size + entries[index].data.count <= CopyFilter.longestEntry {
            taken.insert(index)
            size += entries[index].data.count
        }
        return ClipboardItem(entries: entries.indices.filter(taken.contains).map { entries[$0] })
    }

    /// Straight from the source, so that the colour profile and the resolution stay. The first page
    /// only. The same TIFF gives the same bytes, so that the same picture is found again.
    private static func pngData(fromTIFF data: Data) -> Data? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        let result = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
            let destination = CGImageDestinationCreateWithData(result, png as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImageFromSource(destination, source, 0, nil)
        return CGImageDestinationFinalize(destination) ? result as Data : nil
    }
}
