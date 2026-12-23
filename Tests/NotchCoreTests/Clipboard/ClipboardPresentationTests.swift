import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import NotchCore

/// What a card shows: the parts of a link, and the small picture.
struct ClipboardPresentationTests {
    private func entry(_ text: String) -> ClipboardEntry? {
        ClipboardEntry(
            content: ClipboardItem(entries: [.init(type: "public.utf8-plain-text", data: Data(text.utf8))]),
            copiedAt: Date(timeIntervalSinceReferenceDate: 0))
    }

    @Test(arguments: [
        ("https://example.com", "example.com", ""),
        ("https://example.com/", "example.com", ""),
        ("https://www.example.com/a/b?q=1#top", "www.example.com", "/a/b?q=1#top"),
        ("http://example.com:8080/a", "example.com", ":8080/a"),
        ("https://bank.example@evil.example/a", "evil.example", "/a"),
        ("http://[2001:db8::1]:80/a", "[2001:db8::1]", ":80/a"),
        ("https://مثال.example/صفحة", "مثال.example", "/صفحة"),
    ])
    func aLinkIsItsHostAndTheRest(link: String, host: String, rest: String) throws {
        let parts = try #require(entry(link)?.linkParts)
        #expect(parts.host == host)
        #expect(parts.rest == rest)
    }

    @Test func textHasNoLinkParts() {
        #expect(entry("see https://example.com today")?.linkParts == nil)
    }

    private func png(width: Int, height: Int) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test func aThumbnailFitsTheSizeAskedInItsOwnProportions() async throws {
        let item = ClipboardItem(entries: [.init(type: "public.png", data: try png(width: 400, height: 200))])
        let image = try #require(await ClipboardThumbnail.make(for: item, maxPixel: 100))
        #expect(image.width == 100)
        #expect(image.height == 50)
    }

    @Test func dataThatIsNoPictureGivesNone() async {
        let item = ClipboardItem(entries: [.init(type: "public.png", data: Data([1, 2, 3]))])
        #expect(await ClipboardThumbnail.make(for: item, maxPixel: 100) == nil)
    }
}
