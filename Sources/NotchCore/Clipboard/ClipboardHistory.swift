import Foundation

/// The copies kept for the clipboard tab: the same copy again moves up, a cleaned link replaces its
/// original, and the limits drop the oldest that are not pinned. Holds no pasteboard.
public struct ClipboardHistory: Equatable, Sendable {
    public static let most = 50
    public static let mostPinned = 5
    public static let mostBytes = 50 * 1024 * 1024

    /// In the order they were pinned.
    private var pinnedItems: [ClipboardEntry] = []
    /// Newest first, by `copiedAt`.
    private var otherItems: [ClipboardEntry] = []

    /// Pinned ones first, in the order they were pinned, then the rest, newest first.
    public var entries: [ClipboardEntry] { pinnedItems + otherItems }

    public init() {}

    /// Takes a new copy. False when it was refused, and then nothing has changed.
    @discardableResult
    public mutating func add(_ entry: ClipboardEntry) -> Bool {
        guard entry.size <= CopyFilter.longestEntry else { return false }
        var next = self

        // The newest that is not pinned is checked for a cleaned link, before anything is removed.
        let newest = next.otherItems.first
        var pinIndex: Int?
        if let same = next.entries.first(where: { $0.sameContent(as: entry) }) {
            if let index = next.pinnedItems.firstIndex(where: { $0.id == same.id }) {
                pinIndex = index
                next.pinnedItems.remove(at: index)
            } else {
                next.otherItems.removeAll { $0.id == same.id }
            }
        }
        if let newest, next.isCleanedSibling(newest, of: entry) {
            next.otherItems.removeAll { $0.id == newest.id }
        }

        var placed = entry
        if let pinIndex {
            placed.isPinned = true
            next.pinnedItems.insert(placed, at: min(pinIndex, next.pinnedItems.count))
        } else {
            next.place(placed)
        }

        while next.exceedsLimits {
            guard let oldest = next.otherItems.lastIndex(where: { $0.id != entry.id }) else { return false }
            next.otherItems.remove(at: oldest)
        }
        self = next
        return true
    }

    /// Brings back what "Clear" removed, each by its date. What was copied since stays, the same
    /// content is not brought back twice, and the limits drop the oldest first.
    public mutating func restore(_ removed: [ClipboardEntry]) {
        for entry in removed where !entries.contains(where: { $0.id == entry.id || $0.sameContent(as: entry) }) {
            place(entry)
        }
        while exceedsLimits, !otherItems.isEmpty {
            otherItems.removeLast()
        }
    }

    public mutating func remove(_ id: ClipboardEntry.ID) {
        pinnedItems.removeAll { $0.id == id }
        otherItems.removeAll { $0.id == id }
    }

    /// Everything that is not pinned.
    public mutating func clear() {
        otherItems = []
    }

    /// False when it is already pinned `mostPinned` times, or the entry is not in the history.
    @discardableResult
    public mutating func setPinned(_ id: ClipboardEntry.ID, _ pinned: Bool) -> Bool {
        if pinned {
            if pinnedItems.contains(where: { $0.id == id }) { return true }
            guard pinnedItems.count < Self.mostPinned,
                let index = otherItems.firstIndex(where: { $0.id == id })
            else { return false }
            var entry = otherItems.remove(at: index)
            entry.isPinned = true
            pinnedItems.append(entry)
            return true
        }
        guard let index = pinnedItems.firstIndex(where: { $0.id == id }) else {
            return otherItems.contains { $0.id == id }
        }
        var entry = pinnedItems.remove(at: index)
        entry.isPinned = false
        place(entry)
        return true
    }

    /// It was copied again from the history, which makes it the newest of the ones not pinned.
    public mutating func noteUsed(_ id: ClipboardEntry.ID, at date: Date) {
        if let index = pinnedItems.firstIndex(where: { $0.id == id }),
            let renewed = Self.renewed(pinnedItems[index], at: date)
        {
            pinnedItems[index] = renewed
            return
        }
        guard let index = otherItems.firstIndex(where: { $0.id == id }),
            let renewed = Self.renewed(otherItems[index], at: date)
        else { return }
        otherItems.remove(at: index)
        place(renewed)
    }

    /// The entries whose preview holds every word of `search`, both sides folded by `folded`.
    /// Pictures match no search; an empty search gives everything.
    public func matching(_ search: String, locale: Locale) -> [ClipboardEntry] {
        let words = Self.words(of: search, locale: locale)
        guard !words.isEmpty else { return entries }
        return entries.filter { entry in
            guard let preview = entry.preview else { return false }
            let text = Self.folded(preview, locale: locale)
            return words.allSatisfy { text.contains($0) }
        }
    }

    /// Whether `search` asks for anything, or leaves all the copies shown.
    public static func isSearch(_ search: String, locale: Locale) -> Bool {
        !words(of: search, locale: locale).isEmpty
    }

    private static func words(of search: String, locale: Locale) -> [String] {
        search.split(whereSeparator: \.isWhitespace)
            .map { folded(String($0), locale: locale) }
            .filter { !$0.isEmpty }
    }

    private var exceedsLimits: Bool {
        entries.count > Self.most || entries.reduce(0) { $0 + $1.size } > Self.mostBytes
    }

    /// Whether `other` is the cleaned form of `entry`, or `entry` the cleaned form of `other`.
    private func isCleanedSibling(_ other: ClipboardEntry, of entry: ClipboardEntry) -> Bool {
        // Only links, so that large texts are not decoded and walked through for nothing.
        guard entry.kind == .link, other.kind == .link, let text = entry.fullText, let otherText = other.fullText else { return false }
        return LinkCleaner.clean(otherText) == text || LinkCleaner.clean(text) == otherText
    }

    /// Put by its date, so that a copy with an equal date goes in front of the one already there.
    private mutating func place(_ entry: ClipboardEntry) {
        let index = otherItems.firstIndex { $0.copiedAt <= entry.copiedAt } ?? otherItems.endIndex
        otherItems.insert(entry, at: index)
    }

    /// A copy of `entry` with a new date and the same id and pin state.
    private static func renewed(_ entry: ClipboardEntry, at date: Date) -> ClipboardEntry? {
        guard var copy = ClipboardEntry(id: entry.id, content: entry.content, copiedAt: date) else { return nil }
        copy.isPinned = entry.isPinned
        return copy
    }

    /// Case and accents removed, Arabic marks and tatweel removed, and the letters that are
    /// written in several ways made one.
    private static func folded(_ text: String, locale: Locale) -> String {
        var result = ""
        for scalar in text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale).unicodeScalars {
            switch scalar.value {
            case 0x0640, 0x064B...0x065F, 0x0670, 0x06D6...0x06ED:
                continue
            case 0x0622, 0x0623, 0x0625, 0x0671:
                result.unicodeScalars.append("\u{0627}")
            case 0x0649:
                result.unicodeScalars.append("\u{064A}")
            case 0x0629:
                result.unicodeScalars.append("\u{0647}")
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
