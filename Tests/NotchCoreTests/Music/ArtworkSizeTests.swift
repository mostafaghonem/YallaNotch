import NotchCore
import Testing

struct ArtworkSizeTests {
    @Test func theShortSideFillsTheSquare() {
        #expect(ArtworkSize.longestSide(width: 600, height: 600, filling: 224) == 224)
        #expect(ArtworkSize.longestSide(width: 1280, height: 720, filling: 224) == 399)
        #expect(ArtworkSize.longestSide(width: 720, height: 1280, filling: 224) == 399)
    }

    @Test func neverLargerThanThePictureOrThanAWidePictureNeeds() {
        #expect(ArtworkSize.longestSide(width: 160, height: 90, filling: 224) == 160)
        #expect(ArtworkSize.longestSide(width: 10_000, height: 500, filling: 224) == 896)
    }

    @Test func unknownDimensionsGiveTheSquareSide() {
        #expect(ArtworkSize.longestSide(width: 0, height: 0, filling: 224) == 224)
    }
}
