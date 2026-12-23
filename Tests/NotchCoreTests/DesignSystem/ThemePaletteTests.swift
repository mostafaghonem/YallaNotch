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
    private func backgrounds(
        _ palette: ThemePalette, control: Bool = true, selection: Bool = true
    ) -> [ThemeColor] {
        guard palette.surfaceOpacity < 1 else {
            return [palette.surface, palette.card] + (control ? [palette.control] : [])
                + (selection ? [palette.selection] : [])
        }
        return [ThemeColor(0x000000), ThemeColor(0xFFFFFF)].flatMap { backdrop in
            let surface = palette.surface.over(backdrop, opacity: palette.surfaceOpacity)
            let card = palette.textPrimary.over(surface, opacity: palette.cardWash)
            // A control lies on the surface or on a card.
            let controls = [surface, card].map { palette.textPrimary.over($0, opacity: palette.controlWash) }
            let chosen = palette.textPrimary.over(surface, opacity: palette.selectionWash)
            return [surface, card] + (control ? controls : []) + (selection ? [chosen] : [])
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
                #expect(colour.contrast(with: background) >= 4.5, "c=\(colour) on \(background)")
            }
        }
    }

    @Test(arguments: ThemeID.allCases, [false, true])
    func everyTintReadsWhereItIsUsed(theme: ThemeID, increased: Bool) {
        let palette = ThemePalette(theme, increasedContrast: increased)
        for tint in ThemeTint.allCases {
            // Black's purple is the owner's own, which is only for the surface and a card.
            let isLimited = tint == .purple && theme == .black && !increased
            for background in backgrounds(palette, control: !isLimited, selection: !isLimited) {
                #expect(palette.tint(tint).contrast(with: background) >= 4.5, "\(tint)")
            }
        }
    }

    @Test(arguments: ThemeID.allCases, [false, true])
    func textReadsOnTheAccentFill(theme: ThemeID, increased: Bool) {
        let palette = ThemePalette(theme, increasedContrast: increased)
        #expect(palette.onAccent.contrast(with: palette.accentFill) >= 4.5)
    }

    /// On white the fill has no edge of its own to be seen by.
    @Test(arguments: [false, true])
    func onlyWhiteOutlinesTheAccentFill(increased: Bool) throws {
        let palette = ThemePalette(.white, increasedContrast: increased)
        let edge = try #require(palette.accentFillStroke)
        for background in backgrounds(palette) {
            #expect(edge.contrast(with: background) >= 3)
        }
        #expect(ThemePalette(.black, increasedContrast: increased).accentFillStroke == nil)
        #expect(ThemePalette(.glass, increasedContrast: increased).accentFillStroke == nil)
    }

    @Test(arguments: ThemeID.allCases, [false, true])
    func theTintsOfTheAccentAndOfMeaningAreThoseColours(theme: ThemeID, increased: Bool) {
        let palette = ThemePalette(theme, increasedContrast: increased)
        #expect(palette.tint(.yellow) == palette.accent)
        #expect(palette.tint(.green) == palette.positive)
        #expect(palette.tint(.orange) == palette.warning)
    }

    /// The page of a sticky note: a card with a wash of the note's colour.
    private func pages(_ palette: ThemePalette, _ colour: ThemeTint) -> [ThemeColor] {
        let cards: [ThemeColor] =
            palette.surfaceOpacity < 1
            ? [ThemeColor(0x000000), ThemeColor(0xFFFFFF)].map { backdrop in
                palette.textPrimary.over(
                    palette.surface.over(backdrop, opacity: palette.surfaceOpacity), opacity: palette.cardWash)
            }
            : [palette.card]
        return cards.map { palette.noteMark(colour).over($0, opacity: palette.noteWash) }
    }

    @Test(arguments: ThemeID.allCases, [false, true])
    func aNoteReadsClearlyOnItsPage(theme: ThemeID, increased: Bool) {
        let palette = ThemePalette(theme, increasedContrast: increased)
        for colour in ThemeTint.allCases {
            for page in pages(palette, colour) {
                #expect(palette.textPrimary.contrast(with: page) >= 7, "\(colour)")
                // The words that stand in an empty note.
                #expect(palette.textSecondary.contrast(with: page) >= 4.5, "\(colour)")
            }
        }
    }

    @Test(arguments: ThemeID.allCases)
    func aYellowNoteIsTheOwnersYellow(theme: ThemeID) {
        #expect(ThemePalette(theme).noteMark(.yellow) == ThemeColor(0xFFFF39))
        #expect(ThemePalette(theme).noteMark(.blue) == ThemePalette(theme).tint(.blue))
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
        // Secondary text is measured on the surface and on cards.
        let pairs = zip(
            backgrounds(normal, control: false, selection: false),
            backgrounds(increased, control: false, selection: false))
        for (before, after) in pairs {
            #expect(increased.textSecondary.contrast(with: after) >= 1.25 * normal.textSecondary.contrast(with: before))
        }
    }

    @Test(arguments: ThemeID.allCases)
    func increasedContrastDrawsCardEdgesAndRingsTheSelection(theme: ThemeID) throws {
        let palette = ThemePalette(theme, increasedContrast: true)
        let ring = try #require(palette.selectionStroke)
        // A card lies on the surface, never on a control.
        for background in backgrounds(palette, control: false) {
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
        for tint in ThemeTint.allCases {
            #expect(increased.tint(tint).contrast(with: surface) >= normal.tint(tint).contrast(with: surface))
        }
    }

    @Test func blackSurfaceIsBlackAndEachFillStepsAboveTheLast() {
        let palette = ThemePalette(.black)
        #expect(palette.surface == ThemeColor(0x000000))
        #expect(palette.card == ThemeColor(0x121212))
        #expect(palette.control == ThemeColor(0x1E1E1E))
        #expect(palette.selection == ThemeColor(0x2A2A2A))
        // No edge is to be seen.
        #expect(palette.cardStroke == palette.card)
    }

    @Test func theAccentIsTheOwnersYellow() {
        for theme in ThemeID.allCases {
            #expect(ThemePalette(theme).accentFill == ThemeColor(0xFFFF39))
        }
        #expect(ThemePalette(.black).accent == ThemeColor(0xFFFF39))
        #expect(ThemePalette(.glass).accent == ThemeColor(0xFFFF39))
        #expect(ThemePalette(.black).onAccent == ThemeColor(0x121212))
        #expect(ThemePalette(.white).onAccent == ThemeColor(0x1D1D1F))
    }

    @Test func theTintsOfBlackAreThoseOfTheDesign() {
        let palette = ThemePalette(.black)
        let design: [ThemeTint: UInt32] = [
            .yellow: 0xFFFF39, .green: 0x1ACB58, .orange: 0xFF9228, .pink: 0xFF5E92, .purple: 0xB752EA,
            .blue: 0x4DA3FF,
        ]
        for tint in ThemeTint.allCases {
            #expect(design[tint].map(ThemeColor.init) == palette.tint(tint))
        }
    }
}
