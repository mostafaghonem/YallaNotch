import Foundation

/// The types and data of one clipboard item. Held in memory only, never stored or logged.
public struct ClipboardItem: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let type: String
        public let data: Data

        public init(type: String, data: Data) {
            self.type = type
            self.data = data
        }
    }

    /// In the order the item had them.
    public let entries: [Entry]

    public init(entries: [Entry]) {
        self.entries = entries
    }

    /// Bytes of everything in it.
    var size: Int { entries.reduce(0) { $0 + $1.data.count } }
}

/// What the history read of the only item on the clipboard.
public struct ClipboardReading: Equatable, Sendable {
    public let item: ClipboardItem
    /// Every type the clipboard's item has is in `item`, so that putting it back loses nothing.
    public let isWhole: Bool

    public init(item: ClipboardItem, isWhole: Bool) {
        self.item = item
        self.isWhole = isWhole
    }
}

/// What the watcher asks of a clipboard. The reads that macOS may stop to ask the user about are
/// `async`, so that the app does not freeze while it waits for the answer.
@MainActor
public protocol Clipboard: AnyObject {
    /// Goes up with every change. Reading it reads no contents.
    func changeCount() -> Int
    /// How many items, and the types of the first. No contents. `async` too, as macOS does not say
    /// whether listing the items can make it ask.
    func glance() async -> LinkWatch.Glance
    /// The user has told macOS to refuse this app.
    func isAccessDenied() -> Bool
    /// macOS's own answer, which reads nothing.
    func looksLikeWebLink() async -> Bool
    func readText() async -> String?
    /// The only item with all its types. Nil when it is larger than `limit` bytes, or cannot be
    /// read and written back whole.
    func original(limit: Int) async -> ClipboardItem?
    /// For the history: the types it keeps, and with `wantsWhole` the rest too. See
    /// `ClipboardContents.read`.
    func reading(wantsWhole: Bool) async -> ClipboardReading?
    /// Replaces the contents with the link, as plain text and as URL. The new count, or nil when
    /// it could not be written.
    func write(link: String) -> Int?
    /// Replaces the contents with `item`. The new count, or nil when it could not be written.
    func write(_ item: ClipboardItem) -> Int?
}
