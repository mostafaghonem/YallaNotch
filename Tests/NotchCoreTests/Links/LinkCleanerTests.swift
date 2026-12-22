import Testing
@testable import NotchCore

/// Tracking parameters go. Anything that could change a signed link, a page, or the meaning of a
/// link stays, and text that is not exactly one link is left alone.
struct LinkCleanerTests {
    @Test func removesUtmParametersWhateverTheCase() {
        #expect(LinkCleaner.clean("https://example.com/?UTM_Campaign=x") == "https://example.com/")
    }

    @Test func keepsParametersThatOnlyLookLikeUtm() {
        #expect(LinkCleaner.clean("https://example.com/?utm=1") == nil)
    }

    @Test func removesTheListedNamesOnAnyHost() {
        #expect(LinkCleaner.clean("https://shop.example.com/p?gclid=abc&q=1") == "https://shop.example.com/p?q=1")
    }

    @Test func keepsNamesThatOnlyStartLikeAListedName() {
        #expect(LinkCleaner.clean("https://example.com/p?fbclid_x=1") == nil)
    }

    @Test func removesYouTubeSiPpAndFeatureOnYouTubeHosts() {
        #expect(LinkCleaner.clean("https://www.youtube.com/watch?v=abc&si=xyz") == "https://www.youtube.com/watch?v=abc")
        #expect(LinkCleaner.clean("https://youtu.be/abc?feature=shared") == "https://youtu.be/abc")
        #expect(LinkCleaner.clean("https://m.youtube.com/watch?pp=1&v=abc") == "https://m.youtube.com/watch?v=abc")
    }

    @Test func keepsYouTubeNamesOnOtherHosts() {
        #expect(LinkCleaner.clean("https://example.com/watch?si=1") == nil)
    }

    @Test func keepsYouTubeTimeStamp() {
        #expect(LinkCleaner.clean("https://youtu.be/abc?t=90") == nil)
        #expect(LinkCleaner.clean("https://www.youtube.com/watch?v=abc&t=90&si=1") == "https://www.youtube.com/watch?v=abc&t=90")
    }

    @Test func removesSpotifySiOnOpenSpotify() {
        #expect(LinkCleaner.clean("https://open.spotify.com/track/1?si=abc") == "https://open.spotify.com/track/1")
    }

    @Test func keepsSpotifySiOnOtherHosts() {
        #expect(LinkCleaner.clean("https://spotify.com/track/1?si=abc") == nil)
    }

    @Test func removesSAndTOnXAndTwitter() {
        #expect(LinkCleaner.clean("https://x.com/user/status/1?s=20&t=abc") == "https://x.com/user/status/1")
        #expect(LinkCleaner.clean("https://twitter.com/a?t=1") == "https://twitter.com/a")
    }

    @Test func keepsSAndTOnOtherHosts() {
        #expect(LinkCleaner.clean("https://example.com/a?s=1&t=2") == nil)
    }

    @Test func removesTikTokNamesOnTikTok() {
        #expect(LinkCleaner.clean("https://www.tiktok.com/@u/video/1?_t=abc&_r=1") == "https://www.tiktok.com/@u/video/1")
        #expect(LinkCleaner.clean("https://tiktok.com/v?sender_device=pc&is_from_webapp=1") == "https://tiktok.com/v")
    }

    @Test func keepsTikTokNamesOnOtherHosts() {
        #expect(LinkCleaner.clean("https://example.com/v?_t=1") == nil)
    }

    @Test func keepsLookAlikeHosts() {
        #expect(LinkCleaner.clean("https://notyoutube.com/watch?si=1") == nil)
        #expect(LinkCleaner.clean("https://youtube.com.example.org/watch?si=1") == nil)
    }

    @Test func leavesSignedLinksAlone() {
        #expect(LinkCleaner.clean("https://example.com/a?utm_source=x&sig=abc") == nil)
        #expect(LinkCleaner.clean("https://example.com/a?X-Amz-Signature=1&utm_source=x") == nil)
        #expect(LinkCleaner.clean("https://example.com/a?HMAC=1&utm_source=x") == nil)
    }

    @Test func keepsNamesThatOnlyContainSigOrSigned() {
        #expect(LinkCleaner.clean("https://example.com/a?signed=1&utm_source=x") == "https://example.com/a?signed=1")
    }

    @Test func trimsSpacesAndLineBreaksAtTheEnds() {
        #expect(LinkCleaner.clean("  https://example.com/?utm_source=x \n") == "https://example.com/")
    }

    @Test func acceptsAnySchemeCase() {
        #expect(LinkCleaner.clean("HTTPS://Example.com/?utm_source=x") == "HTTPS://Example.com/")
    }

    @Test func rejectsOtherSchemes() {
        #expect(LinkCleaner.clean("ftp://example.com/?utm_source=x") == nil)
    }

    @Test func rejectsASpaceOrLineBreakInside() {
        #expect(LinkCleaner.clean("https://example.com/a b?utm_source=x") == nil)
        #expect(LinkCleaner.clean("https://a.com/?utm_source=1\nhttps://b.com/?utm_source=2") == nil)
    }

    @Test func rejectsALinkInTheMiddleOfASentence() {
        #expect(LinkCleaner.clean("see https://example.com/?utm_source=x for more") == nil)
    }

    @Test func rejectsTwoLinks() {
        #expect(LinkCleaner.clean("https://a.com/?utm_source=1 https://b.com/?utm_source=2") == nil)
    }

    @Test func allowsUpTo4096Characters() {
        let head = "https://e.com/"
        let tail = "?utm_source=1"
        let pad = String(repeating: "a", count: 4096 - head.count - tail.count)
        #expect(LinkCleaner.clean(head + pad + tail) == head + pad)
        #expect(LinkCleaner.clean(head + pad + "a" + tail) == nil)
    }

    @Test func rejectsUserNameOrPassword() {
        #expect(LinkCleaner.clean("https://user:pw@example.com/?utm_source=x") == nil)
        #expect(LinkCleaner.clean("https://user@example.com/?utm_source=x") == nil)
    }

    @Test func rejectsAHostlessLink() {
        #expect(LinkCleaner.clean("https:///?utm_source=x") == nil)
    }

    @Test func keepsAnArabicPercentEncodedPathExactly() {
        let path = "https://ar.wikipedia.org/wiki/%D9%85%D8%B1%D8%AD%D8%A8%D8%A7"
        #expect(LinkCleaner.clean(path) == nil)
        #expect(LinkCleaner.clean(path + "?utm_source=x") == path)
    }

    @Test func movesTheFragmentWithoutAQuestionMark() {
        #expect(LinkCleaner.clean("https://example.com/?utm_source=a#part") == "https://example.com/#part")
    }

    @Test func keepsEverythingElseByteForByte() {
        #expect(
            LinkCleaner.clean("https://example.com/a?b&utm_source=1&&c=%2B+x&=&d=1&d=2&flag")
                == "https://example.com/a?b&&c=%2B+x&=&d=1&d=2&flag"
        )
    }

    @Test func removesAParameterWithoutAValue() {
        #expect(LinkCleaner.clean("https://example.com/a?utm_source") == "https://example.com/a")
    }

    @Test func givesNilWhenNothingIsRemoved() {
        #expect(LinkCleaner.clean("https://example.com/a?id=7") == nil)
        #expect(LinkCleaner.clean("https://example.com/a") == nil)
    }

    @Test func givesNilForACleanedLinkCleanedAgain() {
        let once = LinkCleaner.clean("https://example.com/a?utm_source=x&id=7") ?? ""
        #expect(once == "https://example.com/a?id=7")
        #expect(LinkCleaner.clean(once) == nil)
    }
}
