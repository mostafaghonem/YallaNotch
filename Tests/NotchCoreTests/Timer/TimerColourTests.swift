import Testing

@testable import NotchCore

struct TimerColourTests {
    /// The tab lies on a card, and its preset buttons are filled on top of that. On glass the card
    /// is a wash over an unknown backdrop, so both extremes are tried. Orange is text on the card
    /// only: on the chosen preset of glass it would not read, so that label is in the text colour.
    @Test(arguments: ThemeID.allCases, [false, true])
    func theTextOfTheTabReadsWhereItLies(theme: ThemeID, increased: Bool) {
        let palette = ThemePalette(theme, increasedContrast: increased)
        var backgrounds = [palette.card, palette.control, palette.selection]
        if palette.surfaceOpacity < 1 {
            backgrounds = [ThemeColor(0x000000), ThemeColor(0xFFFFFF)].flatMap { backdrop in
                let surface = palette.surface.over(backdrop, opacity: palette.surfaceOpacity)
                let card = palette.textPrimary.over(surface, opacity: palette.cardWash)
                return [card] + [palette.controlWash, palette.selectionWash].map {
                    palette.textPrimary.over(card, opacity: $0)
                }
            }
        }
        for colour in [palette.tint(.orange), palette.textSecondary] {
            #expect(colour.contrast(with: backgrounds[0]) >= 4.5, "\(colour) on the card")
        }
        for background in backgrounds {
            #expect(palette.textPrimary.contrast(with: background) >= 4.5, "text on \(background)")
        }
    }
}
