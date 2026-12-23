import Foundation

/// Something that was copied, with what is kept to copy it again. Held in memory only.
public struct ClipboardEntry: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case text, link, image }

    public let id: UUID
    public let kind: Kind
    /// What is written when it is copied again: everything for a link read to be cleaned, else
    /// what `ClipboardContents` keeps of a copy.
    public let content: ClipboardItem
    /// What the row shows and search looks in: the text, at most 500 characters, line breaks and runs
    /// of spaces as one space, none around it. Nil for a picture.
    public let preview: String?
    public let copiedAt: Date
    public internal(set) var isPinned: Bool
    /// Bytes of all of `content`.
    public let size: Int

    /// Nil when there is nothing to show: no text and no picture, or text with nothing to see in it.
    public init?(id: UUID = UUID(), content: ClipboardItem, copiedAt: Date) {
        let text = Self.text(in: content)
        let preview = text.map(Self.preview(of:))
        if let text, let preview, !preview.isEmpty, !Self.pictureDecides(in: content) {
            kind = Self.isLink(text) ? .link : .text
            self.preview = preview
        } else if content.entries.contains(where: { Self.pictureTypes.contains($0.type) }) {
            kind = .image
            self.preview = nil
        } else {
            return nil
        }
        self.id = id
        self.content = content
        self.copiedAt = copiedAt
        isPinned = false
        size = content.size
    }

    /// A link as a card shows it: the host, which says where it goes, and what follows it. A user
    /// name before the host is left out, as it can be made to look like one. Nil for no link.
    public var linkParts: (host: String, rest: String)? {
        guard kind == .link, let preview, let scheme = preview.range(of: "://") else { return nil }
        let address = preview[scheme.upperBound...]
        let authorityEnd = address.firstIndex { "/?#".contains($0) } ?? address.endIndex
        let authority = address[..<authorityEnd].split(separator: "@").last ?? ""
        // A port is not part of the host. An address in brackets has colons of its own.
        let bracket = authority.firstIndex(of: "]")
        let port = authority[(bracket ?? authority.startIndex)...].firstIndex(of: ":") ?? authority.endIndex
        let rest = authority[port...] + address[authorityEnd...]
        return (String(authority[..<port]), rest == "/" ? "" : String(rest))
    }

    /// The picture types the history takes. Shared with `CopyFilter`.
    static let pictureTypes = Set(ClipboardContents.pictureTypes)

    /// Whether there is text with something to see in it.
    static func hasText(in item: ClipboardItem) -> Bool {
        text(in: item).map(preview(of:))?.isEmpty == false
    }

    /// A copied picture comes with its address, which WebKit also gives as plain text: then it is
    /// a picture, not a link. Only an item with `public.url` counts, as office apps add a picture to
    /// ordinary text, also when that text is an address.
    static func pictureDecides(in item: ClipboardItem) -> Bool {
        item.entries.contains { pictureTypes.contains($0.type) }
            && item.entries.contains { $0.type == "public.url" }
            && text(in: item).map(isLink) == true
    }

    /// The whole text, not the preview, which is cut.
    var fullText: String? { Self.text(in: content) }

    /// Two copies are the same when they have the same kind and text, or for pictures the same bytes
    /// of the same types. The preview is compared first, so that large texts are rarely decoded.
    func sameContent(as other: ClipboardEntry) -> Bool {
        guard kind == other.kind else { return false }
        if kind == .image {
            return Self.pictures(in: content) == Self.pictures(in: other.content)
        }
        guard preview == other.preview else { return false }
        return fullText == other.fullText
    }

    private static func pictures(in item: ClipboardItem) -> [ClipboardItem.Entry] {
        item.entries.filter { pictureTypes.contains($0.type) }
    }

    /// The first type that decodes wins. Data that does not decode falls through to the next type.
    static func text(in item: ClipboardItem) -> String? {
        for type in ClipboardContents.textTypes {
            guard let data = item.entries.first(where: { $0.type == type })?.data else { continue }
            if let text = decode(data, type: type) { return text }
        }
        return nil
    }

    private static func decode(_ data: Data, type: String) -> String? {
        guard type == "public.utf16-plain-text" else {
            return String(data: data, encoding: .utf8)
        }
        // Without a byte order mark, macOS writes little-endian.
        if data.starts(with: [0xFE, 0xFF]) {
            return String(data: data.dropFirst(2), encoding: .utf16BigEndian)
        }
        if data.starts(with: [0xFF, 0xFE]) {
            return String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
        }
        return String(data: data, encoding: .utf16LittleEndian)
    }

    /// A link is one http or https address: no space inside, and a host after the scheme.
    private static func isLink(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isWhitespace) else { return false }
        let lower = trimmed.lowercased()
        let scheme = ["https://", "http://"].first { lower.hasPrefix($0) }
        guard let scheme else { return false }
        let host = trimmed.dropFirst(scheme.count).prefix { !"/?#:".contains($0) }
        return !host.isEmpty
    }

    private static let previewLength = 500

    /// Runs of whitespace become one space, and characters that show nothing are dropped. Cut by
    /// characters, so an emoji family or a letter with its marks is never split.
    private static func preview(of text: String) -> String {
        var result = ""
        var count = 0
        var pendingSpace = false
        for character in text {
            if character.isWhitespace {
                pendingSpace = true
                continue
            }
            guard isVisible(character) else { continue }
            let spaceNeeded = pendingSpace && !result.isEmpty
            guard count + (spaceNeeded ? 1 : 0) + 1 <= previewLength else { break }
            if spaceNeeded {
                result.append(" ")
                count += 1
            }
            pendingSpace = false
            result.append(character)
            count += 1
        }
        return result
    }

    /// Controls and invisible format characters show nothing, so text made of them is empty.
    private static func isVisible(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            let category = scalar.properties.generalCategory
            return category != .control && category != .format
        }
    }
}
