import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import NotchCore

private let text = "public.utf8-plain-text"
private let png = "public.png"
private let tiff = "public.tiff"
private let html = "public.html"

/// A made-up TIFF, uncompressed, in Display P3 at 144 dots an inch.
func madeUpTIFF(width: Int, height: Int, pages: Int = 1, noisy: Bool = false) throws -> Data {
    let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
    let context = try #require(
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(colorSpace: space, components: [0.9, 0.2, 0.1, 1])!)
    context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
    if noisy {
        // Random pixels, which no compression makes small.
        let bytes = try #require(context.data).bindMemory(to: UInt8.self, capacity: context.bytesPerRow * height)
        for index in 0..<context.bytesPerRow * height { bytes[index] = index % 4 == 3 ? 255 : .random(in: 0...255) }
    }
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, tiff as CFString, pages, nil))
    let resolution = [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary
    for _ in 0..<pages { CGImageDestinationAddImage(destination, image, resolution) }
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

/// What of a copy is asked for, and what of it is kept.
struct ClipboardContentsTests {
    private let megabyte = 1024 * 1024

    private func item(_ entries: [(String, Data)]) -> ClipboardItem {
        ClipboardItem(entries: entries.map { .init(type: $0.0, data: $0.1) })
    }

    private func kept(_ entries: [(String, Data)]) async -> [String]? {
        await ClipboardContents.entry(of: item(entries), at: .distantPast)?.content.entries.map(\.type)
    }

    private func asked(_ types: [String], wantsWhole: Bool = false, never: Set<String> = []) -> (
        asked: [String], reading: ClipboardReading?
    ) {
        var asked: [String] = []
        let reading = ClipboardContents.read(types, wantsWhole: wantsWhole) {
            asked.append($0)
            return never.contains($0) ? nil : Data($0.utf8)
        }
        return (asked, reading)
    }

    @Test func onlyTheListIsAskedForInItsOrderAndKeptInTheItemsOrder() {
        let types = ["com.example.x", tiff, "com.apple.flat-rtfd", html, "public.pdf", png, text, "public.url"]
        let result = asked(types)
        #expect(result.asked == [text, "public.url", html, "com.apple.flat-rtfd", png])
        #expect(result.reading?.item.entries.map(\.type) == ["com.apple.flat-rtfd", html, png, text, "public.url"])
        #expect(result.reading?.isWhole == false)
    }

    @Test func thePictureAskedForIsTheFirstThatIsGiven() {
        #expect(asked([tiff, "public.heic", "public.jpeg"]).asked == ["public.jpeg"])
        #expect(asked([tiff, png], never: [png]).asked == [png, tiff])
    }

    @Test func aWholeReadingAsksForTheRestToo() {
        let whole = asked(["com.example.x", text], wantsWhole: true)
        #expect(whole.asked == [text, "com.example.x"])
        #expect(whole.reading?.isWhole == true)
        let part = asked(["com.example.x", text], wantsWhole: true, never: ["com.example.x"])
        #expect(part.reading?.isWhole == false)
        #expect(part.reading?.item.entries.map(\.type) == [text])
        #expect(asked([text], never: [text]).reading == nil)
    }

    @Test func aWholeReadingOverAMegabyteIsNotWholeAndReadsNoFurther() {
        var asked: [String] = []
        let reading = ClipboardContents.read(["com.example.x", "com.example.y", text], wantsWhole: true) {
            asked.append($0)
            return Data(count: $0 == text ? 1 : ClipboardWatcher.largestOriginal)
        }
        #expect(asked == [text, "com.example.x"])
        #expect(reading?.isWhole == false)
        #expect(reading?.item.entries.map(\.type) == [text])
    }

    @Test func textStaysWhateverDoesNotFit() async {
        let huge = Data(count: 20 * megabyte)
        #expect(await kept([(html, huge), (png, huge), (text, Data("a".utf8))]) == [text])
        let small = Data(count: megabyte)
        #expect(await kept([(html, small), (png, small), (text, Data("a".utf8))]) == [html, png, text])
        #expect(await kept([(png, Data(count: megabyte + 1)), (text, Data("a".utf8))]) == [text])
    }

    @Test func aTextOverTenMegabytesIsRefused() async {
        let long = Data(repeating: 0x61, count: 10 * megabyte + 1)
        #expect(await kept([(text, long), ("public.url", Data("b".utf8)), (png, Data([1]))]) == nil)
    }

    @Test func aPictureGetsTheRoomFirst() async {
        let picture = Data(count: 9 * megabyte)
        #expect(await kept([(html, Data(count: 2 * megabyte)), (png, picture)]) == [png])
        #expect(await kept([(html, Data(count: megabyte)), (png, picture)]) == [html, png])
        #expect(await kept([(png, Data(count: 10 * megabyte + 1)), (html, Data([1]))]) == nil)
        // Text with nothing to see in it does not decide.
        #expect(await kept([(text, Data(" ".utf8)), (png, Data(count: 2 * megabyte))]) == [text, png])
    }

    private func entry(_ entries: [(String, Data)]) async -> ClipboardEntry? {
        await ClipboardContents.entry(of: item(entries), at: .distantPast)
    }

    private let address = Data("https://example.com/photo".utf8)

    /// What WebKit writes for "Copy Image": the picture and where it came from.
    @Test func aPictureCopiedWithItsAddressIsAPicture() async throws {
        let original = try madeUpTIFF(width: 800, height: 600, noisy: true)
        let entry = try #require(
            await entry([
                (tiff, original), ("public.url", address), ("public.url-name", address), (text, address),
            ]))
        #expect(entry.kind == .image)
        #expect(entry.preview == nil)
        #expect(entry.linkParts == nil)
        #expect(entry.content.entries.map(\.type) == [png, "public.url", "public.url-name", text])
        #expect(entry.content.entries[0].data.count > megabyte)
    }

    @Test func aPictureWithItsAddressGetsTheRoomFirst() async {
        let picture = Data(count: 10 * megabyte - address.count)
        #expect(await kept([(text, address), (png, picture), ("public.url", address)]) == [png, "public.url"])
        #expect(await kept([(png, Data(count: 10 * megabyte + 1)), ("public.url", address)]) == nil)
    }

    @Test func whatElseDecidesBetweenATextAndAPicture() async {
        let picture = Data([1, 2, 3])
        #expect(await entry([(png, picture), (html, Data("<img>".utf8))])?.kind == .image)
        #expect(await entry([(text, address), (png, picture)])?.kind == .link)
        let words = Data("see this".utf8)
        #expect(await entry([(text, words), ("public.url", address), (png, picture)])?.kind == .text)
        #expect(await entry([(text, address), ("public.url", address)])?.kind == .link)
    }

    private func properties(_ data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test func aFullScreenTIFFBecomesAPNGWithItsSizeProfileAndResolution() async throws {
        let original = try madeUpTIFF(width: 3000, height: 2000)
        #expect(original.count > 20 * megabyte)
        let entry = try #require(await ClipboardContents.entry(of: item([(tiff, original)]), at: .distantPast))
        #expect(entry.kind == .image)
        #expect(entry.content.entries.map(\.type) == [png])
        #expect(entry.size < 10 * megabyte)
        let converted = try properties(entry.content.entries[0].data)
        #expect(converted[kCGImagePropertyPixelWidth] as? Int == 3000)
        #expect(converted[kCGImagePropertyPixelHeight] as? Int == 2000)
        #expect(converted[kCGImagePropertyProfileName] as? String == "Display P3")
        #expect((converted[kCGImagePropertyDPIWidth] as? Double)?.rounded() == 144)
    }

    @Test func theSameTIFFTwiceIsOneEntry() async throws {
        let original = try madeUpTIFF(width: 60, height: 40, pages: 2)
        let first = try #require(await ClipboardContents.entry(of: item([(tiff, original)]), at: .distantPast))
        try await Task.sleep(for: .seconds(1.1))
        let second = try #require(await ClipboardContents.entry(of: item([(tiff, original)]), at: .now))
        #expect(first.content == second.content)
        var history = ClipboardHistory()
        history.add(first)
        history.add(second)
        #expect(history.entries.map(\.id) == [second.id])
        let source = try #require(CGImageSourceCreateWithData(first.content.entries[0].data as CFData, nil))
        #expect(CGImageSourceGetCount(source) == 1)
    }

    @Test func aTIFFThatCannotBeConvertedIsKeptAsItIsWhenItFits() async {
        #expect(await kept([(tiff, Data([1, 2, 3]))]) == [tiff])
        #expect(await kept([(tiff, Data(count: 10 * megabyte + 1))]) == nil)
    }
}
