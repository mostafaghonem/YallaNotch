import Foundation
import Testing
@testable import NotchCore

/// What a copy becomes: its kind, what the row shows, and how big it is. Only made-up data.
struct ClipboardEntryTests {
    private let when = Date(timeIntervalSinceReferenceDate: 0)

    private func text(_ types: [(String, Data)]) -> ClipboardItem {
        ClipboardItem(entries: types.map { .init(type: $0.0, data: $0.1) })
    }

    private func utf8(_ string: String) -> ClipboardItem {
        text([("public.utf8-plain-text", Data(string.utf8))])
    }

    private func picture(_ count: Int = 4, tag: UInt8 = 1, type: String = "public.png") -> ClipboardItem {
        text([(type, Data(repeating: tag, count: count))])
    }

    private func entry(_ item: ClipboardItem) -> ClipboardEntry? {
        ClipboardEntry(content: item, copiedAt: when)
    }

    @Test func plainTextIsTextWithItsOwnPreview() {
        let made = entry(utf8("Hello there"))
        #expect(made?.kind == .text)
        #expect(made?.preview == "Hello there")
    }

    @Test func oneWebAddressIsALink() {
        #expect(entry(utf8("https://example.com/a?id=7"))?.kind == .link)
        #expect(entry(utf8("HTTP://Example.com"))?.kind == .link)
        #expect(entry(utf8("  https://example.com \n"))?.kind == .link)
    }

    @Test func somethingThatIsNotOneAddressIsText() {
        #expect(entry(utf8("https://"))?.kind == .text)
        #expect(entry(utf8("https://a.com/x y"))?.kind == .text)
        #expect(entry(utf8("see https://a.com"))?.kind == .text)
        #expect(entry(utf8("ftp://a.com"))?.kind == .text)
        #expect(entry(utf8("https:///path"))?.kind == .text)
    }

    @Test func aPictureIsAPictureWithNoPreview() {
        let made = entry(picture())
        #expect(made?.kind == .image)
        #expect(made?.preview == nil)
    }

    @Test func everyPictureTypeCounts() {
        for type in ["public.png", "public.tiff", "public.jpeg", "public.heic"] {
            #expect(entry(picture(type: type))?.kind == .image)
        }
    }

    @Test func textWinsOverAPictureInTheSameItem() {
        let both = text([("public.utf8-plain-text", Data("Note".utf8)), ("public.png", Data([1, 2]))])
        #expect(entry(both)?.kind == .text)
    }

    @Test func anEmptyTextGivesWayToThePicture() {
        let empty = text([("public.utf8-plain-text", Data()), ("public.png", Data([1]))])
        let spaces = text([("public.utf8-plain-text", Data(" \n\t ".utf8)), ("public.png", Data([1]))])
        #expect(entry(empty)?.kind == .image)
        #expect(entry(spaces)?.kind == .image)
    }

    @Test func nothingToSeeGivesNoEntry() {
        #expect(entry(utf8("")) == nil)
        #expect(entry(utf8(" \n ")) == nil)
        #expect(entry(utf8("\u{200B}\u{FEFF}")) == nil)
        #expect(entry(utf8("\u{202E}\u{7}")) == nil)
        #expect(entry(text([("public.plain-text", Data("Hi".utf8))])) == nil)
        #expect(entry(ClipboardItem(entries: [])) == nil)
    }

    @Test func invisibleCharactersWithAPictureLeaveThePicture() {
        let item = text([("public.utf8-plain-text", Data("\u{200B}\u{202E}".utf8)), ("public.png", Data([1]))])
        #expect(entry(item)?.kind == .image)
    }

    @Test func undecodableTextGivesNoText() {
        let broken = text([("public.utf8-plain-text", Data([0xFF, 0xFE, 0xFD]))])
        #expect(entry(broken) == nil)
    }

    @Test func aTextTypeThatDoesNotDecodeFallsThroughToTheNextType() {
        let item = text([
            ("public.utf8-plain-text", Data([0xFF])),
            ("NSStringPboardType", Data("Old".utf8)),
        ])
        #expect(entry(item)?.preview == "Old")
    }

    @Test func utf8BeatsTheOtherTextTypes() {
        let item = text([
            ("public.url", Data("https://a.com".utf8)),
            ("NSStringPboardType", Data("Old".utf8)),
            ("public.utf8-plain-text", Data("New".utf8)),
        ])
        #expect(entry(item)?.preview == "New")
    }

    @Test func nsStringTypeIsReadAsUTF8() {
        let item = text([("NSStringPboardType", Data("مرحبا".utf8))])
        #expect(entry(item)?.preview == "مرحبا")
    }

    @Test func utf16WithAByteOrderMarkIsRead() {
        let little = text([("public.utf16-plain-text", Data([0xFF, 0xFE, 0x48, 0x00, 0x69, 0x00]))])
        let big = text([("public.utf16-plain-text", Data([0xFE, 0xFF, 0x00, 0x48, 0x00, 0x69]))])
        #expect(entry(little)?.preview == "Hi")
        #expect(entry(big)?.preview == "Hi")
    }

    @Test func utf16WithoutAByteOrderMarkIsLittleEndian() {
        let bare = text([("public.utf16-plain-text", Data([0x48, 0x00, 0x69, 0x00]))])
        #expect(entry(bare)?.preview == "Hi")
    }

    @Test func urlTypeIsTextWhenNothingElseIs() {
        let made = entry(text([("public.url", Data("https://a.com/x".utf8))]))
        #expect(made?.kind == .link)
        #expect(made?.preview == "https://a.com/x")
    }

    @Test func linesAndRunsOfSpacesBecomeOneSpace() {
        #expect(entry(utf8("a\n\n  b\tc\r\nd"))?.preview == "a b c d")
        #expect(entry(utf8("  padded  "))?.preview == "padded")
    }

    @Test func aPreviewIsCutAtFiveHundredCharacters() {
        let long = String(repeating: "a", count: 600)
        #expect(entry(utf8(long))?.preview == String(repeating: "a", count: 500))
    }

    @Test func theCutLeavesNoSpaceAtTheEnd() {
        let text = String(repeating: "a", count: 499) + " bbb"
        #expect(entry(utf8(text))?.preview == String(repeating: "a", count: 499))
    }

    @Test func theCutNeverSplitsAnEmojiFamily() {
        let family = "👨‍👩‍👧"
        let made = entry(utf8(String(repeating: family, count: 501)))
        #expect(made?.preview == String(repeating: family, count: 500))
    }

    @Test func sizeIsTheBytesOfAllTheContent() {
        let item = text([("public.utf8-plain-text", Data("abc".utf8)), ("public.png", Data(count: 10))])
        #expect(entry(item)?.size == 13)
    }

    @Test func aNewEntryIsNotPinnedAndKeepsItsDate() {
        let made = entry(utf8("x"))
        #expect(made?.isPinned == false)
        #expect(made?.copiedAt == when)
    }

    @Test func theSameTextMakesTheSameContent() {
        let one = entry(utf8("https://a.com/?utm_source=1"))!
        let two = entry(utf8("https://a.com/?utm_source=1"))!
        #expect(one.sameContent(as: two))
    }

    @Test func textsThatShareAPreviewAreDifferent() {
        let shared = String(repeating: "a", count: 500)
        let one = entry(utf8(shared + "x"))!
        let two = entry(utf8(shared + "y"))!
        #expect(one.preview == two.preview)
        #expect(!one.sameContent(as: two))
    }
}
