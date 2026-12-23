import AppKit
import Foundation
import Testing
@testable import NotchCore

/// The real pasteboard code, on a private pasteboard of its own. The general one is never touched.
@MainActor
struct SystemClipboardTests {
    private func withPasteboard(_ body: (NSPasteboard, SystemClipboard) async throws -> Void) async throws {
        let name = NSPasteboard.Name("notch.tests.\(UUID().uuidString)")
        let pasteboard = NSPasteboard(name: name)
        defer { pasteboard.releaseGlobally() }
        try await body(pasteboard, SystemClipboard(name: name))
    }

    private let custom = NSPasteboard.PasteboardType("com.example.notch.custom")

    /// A link as a browser copies it: several types of one item.
    private func copyRich(_ text: String, to pasteboard: NSPasteboard) {
        let item = NSPasteboardItem()
        item.setString("<a href=\"\(text)\">page</a>", forType: .html)
        item.setData(Data([0x7B, 0x5C, 0x72, 0x74, 0x66, 0x7D]), forType: .rtf)
        item.setString(text, forType: .string)
        item.setString(text, forType: .URL)
        item.setData(Data([0, 1, 2, 255]), forType: custom)
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
    }

    private func contents(_ pasteboard: NSPasteboard) -> [String] {
        (pasteboard.pasteboardItems ?? []).flatMap { item in
            item.types.map { "\($0.rawValue)=\(item.data(forType: $0)?.base64EncodedString() ?? "nil")" }
        }
    }

    @Test func glanceGivesCountItemsAndTypes() async throws {
        try await withPasteboard { pasteboard, clipboard in
            copyRich(tracked, to: pasteboard)
            let glance = await clipboard.glance()
            #expect(glance.changeCount == pasteboard.changeCount)
            #expect(clipboard.changeCount() == pasteboard.changeCount)
            #expect(glance.itemCount == 1)
            #expect(glance.types.contains("public.utf8-plain-text"))
            #expect(glance.types.contains(custom.rawValue))
            #expect(!clipboard.isAccessDenied())
        }
    }

    @Test(arguments: [("https://example.com/a?utm_source=x", true), ("two words of a note", false)])
    func macOSSaysWhetherItLooksLikeALink(text: String, isLink: Bool) async throws {
        try await withPasteboard { pasteboard, clipboard in
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            #expect(await clipboard.looksLikeWebLink() == isLink)
        }
    }

    @Test func textFallsBackToTheURL() async throws {
        try await withPasteboard { pasteboard, clipboard in
            pasteboard.clearContents()
            pasteboard.setString(tracked, forType: .URL)
            #expect(await clipboard.readText() == tracked)
        }
    }

    @Test func theCleanLinkIsTextAndURLAlone() async throws {
        try await withPasteboard { pasteboard, clipboard in
            copyRich(tracked, to: pasteboard)
            let written = try #require(clipboard.write(link: cleaned))
            #expect(written == pasteboard.changeCount)
            #expect(pasteboard.pasteboardItems?.count == 1)
            #expect(pasteboard.pasteboardItems?.first?.types == [.string, .URL])
            #expect(pasteboard.string(forType: .string) == cleaned)
            #expect(pasteboard.string(forType: .URL) == cleaned)
        }
    }

    @Test func theOriginalComesBackByteForByte() async throws {
        try await withPasteboard { pasteboard, clipboard in
            copyRich(tracked, to: pasteboard)
            let before = contents(pasteboard)
            let original = try #require(await clipboard.original(limit: 1_000_000))
            _ = clipboard.write(link: cleaned)
            let written = try #require(clipboard.write(original))
            #expect(written == pasteboard.changeCount)
            #expect(contents(pasteboard) == before)
        }
    }

    /// Older apps and browsers declare types by their old names, some of which are not identifiers.
    @Test func typesWithOldNamesComeBackToo() async throws {
        try await withPasteboard { pasteboard, clipboard in
            let names = ["NSStringPboardType", "WebURLsWithTitlesPboardType", "NeXT smart paste pasteboard type"]
            let types = names.map { NSPasteboard.PasteboardType($0) }
            pasteboard.declareTypes(types, owner: nil)
            for (index, type) in types.enumerated() {
                #expect(pasteboard.setData(Data("\(tracked) \(index)".utf8), forType: type))
            }
            let before = contents(pasteboard)
            let original = try #require(await clipboard.original(limit: 1_000_000))
            _ = clipboard.write(link: cleaned)
            _ = try #require(clipboard.write(original))
            #expect(contents(pasteboard) == before)
            for type in types { #expect(pasteboard.data(forType: type) != nil) }
        }
    }

    @Test func anOriginalOverTheLimitIsNotTaken() async throws {
        try await withPasteboard { pasteboard, clipboard in
            copyRich(tracked, to: pasteboard)
            let size = try #require(await clipboard.original(limit: .max))
                .entries.reduce(0) { $0 + $1.data.count }
            #expect(await clipboard.original(limit: size) != nil)
            #expect(await clipboard.original(limit: size - 1) == nil)
        }
    }

    /// Some apps declare a type and never give it. The history takes the rest.
    @Test func aTypeNeverGivenIsSkippedByTheHistoryAlone() async throws {
        try await withPasteboard { pasteboard, clipboard in
            pasteboard.declareTypes([.string, custom], owner: nil)
            pasteboard.setString(tracked, forType: .string)
            #expect(await clipboard.original(limit: .max) == nil)
            let reading = try #require(await clipboard.reading(wantsWhole: true))
            #expect(!reading.isWhole)
            #expect(reading.item.entries.map(\.type) == ["public.utf8-plain-text"])
        }
    }

    /// Records what a pasteboard asks it to produce.
    private nonisolated final class Provider: NSObject, NSPasteboardItemDataProvider, @unchecked Sendable {
        private let lock = NSLock()
        private var record: [String] = []
        private let data: [String: Data]

        init(_ data: [String: Data]) { self.data = data }

        var asked: [String] { lock.withLock { record } }

        func pasteboard(
            _ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType
        ) {
            lock.withLock { record.append(type.rawValue) }
            if let bytes = data[type.rawValue] { item.setData(bytes, forType: type) }
        }
    }

    @Test func aTypeTheHistoryDoesNotKeepIsNeverAskedFor() async throws {
        try await withPasteboard { pasteboard, clipboard in
            let provider = Provider([
                "public.utf8-plain-text": Data("a sentence".utf8),
                "public.png": Data(count: 20 * 1024 * 1024),
                "public.tiff": Data(count: 100),
                custom.rawValue: Data(count: 100),
            ])
            let item = NSPasteboardItem()
            let types = ["public.utf8-plain-text", "public.png", "public.tiff", custom.rawValue]
            item.setDataProvider(provider, forTypes: types.map { .init($0) })
            pasteboard.clearContents()
            pasteboard.writeObjects([item])

            let reading = try #require(await clipboard.reading(wantsWhole: false))
            #expect(provider.asked == ["public.utf8-plain-text", "public.png"])
            let entry = try #require(await ClipboardContents.entry(of: reading.item, at: .distantPast))
            #expect(entry.preview == "a sentence")
            #expect(entry.content.entries.map(\.type) == ["public.utf8-plain-text"])
        }
    }

    /// The whole feature on a real pasteboard: copy, clean, undo.
    @Test func cleansAndRestoresOnARealPasteboard() async throws {
        try await withPasteboard { pasteboard, clipboard in
            var alerts: [UUID] = []
            let cleanup = ClipboardWatcher(
                open: { clipboard }, now: { Date(timeIntervalSinceReferenceDate: 0) }, every: { _ in {} },
                cleaned: { alerts.append($0) }, refused: { _ in })
            cleanup.setCleansLinks(true)
            copyRich(tracked, to: pasteboard)
            let before = contents(pasteboard)
            await cleanup.look()
            #expect(pasteboard.string(forType: .string) == cleaned)
            cleanup.restore(try #require(alerts.first))
            #expect(contents(pasteboard) == before)
        }
    }

    private let tracked = "https://example.com/a?utm_source=x&id=7"
    private let cleaned = "https://example.com/a?id=7"
}
