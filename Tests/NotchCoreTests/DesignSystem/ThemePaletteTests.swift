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

    /// Everything text is drawn on. For glass the backdrop is unknown, so both extremes are tried:
    /// a white and a black one behind the tint, blended in sRGB as the compositor does. The
    /// material's own blur and highlights are not part of this model.
    private func backgrounds(_ palette: ThemePalette, selection: Bool = true) -> [ThemeColor] {
        guard palette.surfaceOpacity < 1 else {
            return [palette.surface, palette.card] + (selection ? [palette.selection] : [])
        }
        return [ThemeColor(0x000000), ThemeColor(0xFFFFFF)].flatMap { backdrop in
            let surface = palette.surface.over(backdrop, opacity: palette.surfaceOpacity)
            let card = palette.textPrimary.over(surface, opacity: palette.cardWash)
            let chosen = palette.textPrimary.over(surface, opacity: palette.selectionWash)
            return [surface, card] + (selection ? [chosen] : [])
        }
    }

    @Test(arguments: ThemeID.allCases, [false, true])
    func textReadsOnEveryBackground(theme: ThemeID, increased: Bool) {
        let palette = ThemePalette(theme, increasedContrast: increased)
        for background in backgrounds(palette) {
            for colour in [
                palette.textPrimary, palette.textSecondary, palette.accent,
                palette.positive, palette.warning, palette.critical,
            ] {
                #expect(colour.contrast(with: background) >= 4.5)
            }
        }
    }

    @Test func blendingRunsFromTheBackdropToTheColour() {
        let white = ThemeColor(0xFFFFFF)
        let black = ThemeColor(0x000000)
        #expect(black.over(white, opacity: 0) == white)
        #expect(black.over(white, opacity: 1) == black)
        #expect(abs(black.over(white, opacity: 0.8).red - 0.2) < 0.0001)
    }

    @Test(arguments: ThemeID.allCases)
    func onlyGlassLetsAnythingThrough(theme: ThemeID) {
        for increased in [false, true] {
            let palette = ThemePalette(theme, increasedContrast: increased)
            #expect((palette.surfaceOpacity < 1) == (theme == .glass))
        }
    }

    @Test(arguments: ThemeID.allCases)
    func increasedContrastMakesSecondaryTextClearlyStronger(theme: ThemeID) {
        let normal = ThemePalette(theme)
        let increased = ThemePalette(theme, increasedContrast: true)
        // Secondary text is on the surface and on cards, not on a selection.
        for (before, after) in zip(backgrounds(normal, selection: false), backgrounds(increased, selection: false)) {
            #expect(increased.textSecondary.contrast(with: after) >= 1.25 * normal.textSecondary.contrast(with: before))
        }
    }

    @Test(arguments: ThemeID.allCases)
    func increasedContrastDrawsCardEdgesAndRingsTheSelection(theme: ThemeID) throws {
        let palette = ThemePalette(theme, increasedContrast: true)
        let ring = try #require(palette.selectionStroke)
        for background in backgrounds(palette) {
            #expect(palette.cardStroke.contrast(with: background) >= 3)
            #expect(ring.contrast(with: background) >= 3)
        }
        #expect(ThemePalette(theme).selectionStroke == nil)
    }

    @Test(arguments: ThemeID.allCases)
    func increasedContrastNeverWeakensAColour(theme: ThemeID) {
        let normal = ThemePalette(theme)
        let increased = ThemePalette(theme, increasedContrast: true)
        let surface = normal.surface
        #expect(increased.surface == surface)
        for colour in [\ThemePalette.textPrimary, \.textSecondary, \.accent, \.positive, \.warning, \.critical] {
            #expect(increased[keyPath: colour].contrast(with: surface) >= normal[keyPath: colour].contrast(with: surface))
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
