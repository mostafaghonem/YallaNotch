import Foundation

/// The longest a note can be, held while it is edited: what goes past it is cut off the end of
/// what is coming in, never inside a character.
public enum NoteLimit {
    /// The part of `insertion` that may replace `range` (UTF-16) of `text`. Nil when all of it may.
    public static func cut(
        _ insertion: String, replacing range: NSRange, in text: String, longest: Int = Note.longestText
    ) -> String? {
        // Taking away is always allowed.
        guard !insertion.isEmpty else { return nil }
        let string = text as NSString
        // No text has more characters than UTF-16 units, and those are counted at once.
        guard string.length - range.length + (insertion as NSString).length > longest else { return nil }
        func count(with part: String) -> Int {
            var result = string.replacingCharacters(in: range, with: part)
            // Bridged from `NSString`, whose characters are slow to count.
            result.makeContiguousUTF8()
            return result.count
        }
        func fits(_ part: String) -> Bool {
            count(with: part) <= longest
        }
        // Counted on the result: a mark typed after a letter adds no character.
        guard !fits(insertion) else { return nil }
        let kept = count(with: "")
        var part = insertion.prefix(max(longest - kept, 0))
        while !part.isEmpty && !fits(String(part)) {
            part = part.dropLast()
        }
        return String(part)
    }
}
