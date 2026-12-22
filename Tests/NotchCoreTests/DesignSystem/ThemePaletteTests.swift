import Testing

@testable import NotchCore

struct ThemePaletteTests {
    @Test func contrastRunsFromOneToTwentyOne() {
        let black = ThemeColor(0x000000)
        let white = ThemeColor(0xFFFFFF)
        #expect(black.contrast(with: black) == 1)
        #expect(abs(white.contrast(with: black) - 21) < 0.001)
        #expect(white.contrast(with: black) == black.contrast(with: white))
    }

    @Test func contrastMatchesAPublishedPair() {
        // #777777 on white is the well-known near miss at 4.48:1.
        #expect(abs(ThemeColor(0x777777).contrast(with: ThemeColor(0xFFFFFF)) - 4.48) < 0.01)
    }

    @Test(arguments: ThemeID.allCases)
    func textReadsOnSurfaceAndCard(theme: ThemeID) {
        let palette = ThemePalette(theme)
        for background in [palette.surface, palette.card] {
            #expect(palette.textPrimary.contrast(with: background) >= 4.5)
            #expect(palette.textSecondary.contrast(with: background) >= 4.5)
        }
    }

    /// Accent and state colours label and fill things that have to be told apart.
    @Test(arguments: ThemeID.allCases)
    func meaningfulColoursReadOnSurfaceAndCard(theme: ThemeID) {
        let palette = ThemePalette(theme)
        for background in [palette.surface, palette.card] {
            for colour in [palette.accent, palette.positive, palette.warning, palette.critical] {
                #expect(colour.contrast(with: background) >= 4.5)
            }
        }
    }

    @Test func blackSurfaceIsBlackAndTheCardStepsAboveIt() {
        let palette = ThemePalette(.black)
        #expect(palette.surface == ThemeColor(0x000000))
        let step = palette.card.contrast(with: palette.surface)
        #expect(step > 1.15 && step < 1.5)
    }

    @Test func accentIsTheApricotOfTheBrief() {
        #expect(ThemePalette(.black).accent == ThemeColor(0xFFB35C))
        #expect(ThemePalette(.glass).accent == ThemeColor(0xFFB35C))
        #expect(ThemePalette(.white).accent == ThemeColor(0xA8500A))
    }
}
