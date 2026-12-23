import AppKit

/// A macOS pasteboard, found by name each time: the app gives the general one, tests a private one.
public final class SystemClipboard: Clipboard {
    private let name: NSPasteboard.Name

    public init(name: NSPasteboard.Name) {
        self.name = name
    }

    private var pasteboard: NSPasteboard { NSPasteboard(name: name) }

    public func changeCount() -> Int { pasteboard.changeCount }

    public func glance() async -> LinkWatch.Glance { await Self.glance(name) }

    public func isAccessDenied() -> Bool { pasteboard.accessBehavior == .alwaysDeny }

    public func looksLikeWebLink() async -> Bool { await Self.detectWebLink(name) }

    public func readText() async -> String? { await Self.text(name) }

    public func original(limit: Int) async -> ClipboardItem? {
        await Self.read(name, limit: limit, skipsUnreadable: false)?.item
    }

    public func reading(limit: Int) async -> ClipboardReading? {
        await Self.read(name, limit: limit, skipsUnreadable: true)
    }

    public func write(link: String) -> Int? {
        let item = NSPasteboardItem()
        guard item.setString(link, forType: .string), item.setString(link, forType: .URL) else { return nil }
        return replaceContents(with: item)
    }

    public func write(_ item: ClipboardItem) -> Int? {
        Self.pasteboardItem(item).flatMap(replaceContents)
    }

    private func replaceContents(with item: NSPasteboardItem) -> Int? {
        let pasteboard = pasteboard
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else { return nil }
        return pasteboard.changeCount
    }

    /// A new item every time: one that has been on a pasteboard cannot be written again.
    private nonisolated static func pasteboardItem(_ item: ClipboardItem) -> NSPasteboardItem? {
        let result = NSPasteboardItem()
        for entry in item.entries {
            guard result.setData(entry.data, forType: .init(entry.type)) else { return nil }
        }
        return result
    }

    // Off the main thread: macOS may hold a read until the user has answered its question.

    @concurrent
    private nonisolated static func glance(_ name: NSPasteboard.Name) async -> LinkWatch.Glance {
        let pasteboard = NSPasteboard(name: name)
        // Before the items: a copy made in between then fails the later count checks, instead of
        // pairing the new count with the old item's harmless types.
        let count = pasteboard.changeCount
        let items = pasteboard.pasteboardItems ?? []
        return LinkWatch.Glance(
            changeCount: count, itemCount: items.count, types: items.first?.types.map(\.rawValue) ?? [])
    }

    @concurrent
    private nonisolated static func detectWebLink(_ name: NSPasteboard.Name) async -> Bool {
        let found = try? await NSPasteboard(name: name).detectedPatterns(for: [\.probableWebURL])
        return found?.contains(\.probableWebURL) == true
    }

    @concurrent
    private nonisolated static func text(_ name: NSPasteboard.Name) async -> String? {
        let pasteboard = NSPasteboard(name: name)
        return pasteboard.string(forType: .string) ?? pasteboard.string(forType: .URL)
    }

    /// A type can be declared and never given. Without `skipsUnreadable`, one such type gives nil.
    @concurrent
    private nonisolated static func read(
        _ name: NSPasteboard.Name, limit: Int, skipsUnreadable: Bool
    ) async -> ClipboardReading? {
        guard let items = NSPasteboard(name: name).pasteboardItems, items.count == 1, let item = items.first
        else { return nil }
        var entries: [ClipboardItem.Entry] = []
        var size = 0
        var isWhole = true
        for type in item.types {
            guard let data = item.data(forType: type),
                NSPasteboardItem().setData(data, forType: type)
            else {
                // What could not be put back is not taken away.
                guard skipsUnreadable else { return nil }
                isWhole = false
                continue
            }
            size += data.count
            guard size <= limit else { return nil }
            entries.append(.init(type: type.rawValue, data: data))
        }
        guard !entries.isEmpty || !skipsUnreadable else { return nil }
        return ClipboardReading(item: ClipboardItem(entries: entries), isWhole: isWhole)
    }
}
