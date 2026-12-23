import Foundation

/// What Return does in a list: a line that begins with "- " or "• " gives the next line the same
/// start, and Return on an item with nothing in it ends the list. Ranges are UTF-16, as a text
/// view counts.
public enum ListReturn {
    public static let markers = ["- ", "• "]

    public struct Edit: Equatable, Sendable {
        /// What is replaced. The caret belongs after `text`.
        public let range: NSRange
        public let text: String

        public init(range: NSRange, text: String) {
            self.range = range
            self.text = text
        }
    }

    /// Nil when Return does what it always does.
    public static func edit(in text: String, selection: NSRange) -> Edit? {
        let string = text as NSString
        guard selection.location >= 0, NSMaxRange(selection) <= string.length else { return nil }
        var start = 0
        var contentsEnd = 0
        string.getLineStart(
            &start, end: nil, contentsEnd: &contentsEnd,
            for: NSRange(location: selection.location, length: 0))
        let line = string.substring(with: NSRange(location: start, length: contentsEnd - start))
        guard let marker = markers.first(where: { line.hasPrefix($0) }) else { return nil }
        let markerEnd = start + marker.utf16.count
        // Return before the item's text moves the whole item down, marker and all.
        guard selection.location >= markerEnd else { return nil }
        let isEmpty = line.dropFirst(marker.count).allSatisfy(\.isWhitespace)
        if isEmpty && selection.length == 0 {
            return Edit(range: NSRange(location: start, length: contentsEnd - start), text: "")
        }
        return Edit(range: selection, text: "\n" + marker)
    }
}
