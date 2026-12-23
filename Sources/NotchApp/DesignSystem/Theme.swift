import NotchCore
import SwiftUI

/// The look of one theme: colours and radii from here, fonts from `Theme.Fonts`, spacing from `Theme.Metrics`.
nonisolated struct Theme: Sendable {
    let surface: Color
    let card: Color
    let cardStroke: Color
    /// The fill of a button or field on a card, and of the others beside a chosen one.
    let control: Color
    /// The fill of the chosen one of a set, and the ring Increase Contrast draws around it.
    let selection: Color
    let selectionStroke: Color?
    let textPrimary: Color
    let textSecondary: Color
    /// The accent as text, a symbol, a focus ring or an outline.
    let accent: Color
    /// The accent as a fill, the text on it, and the edge it needs where it has none of its own.
    let accentFill: Color
    let onAccent: Color
    let accentFillStroke: Color?
    let positive: Color
    let warning: Color
    let critical: Color
    /// How much of its colour is washed over a card to make the page of a sticky note.
    let noteWash: Double
    private let noteMarks: [ThemeTint: Color]
    private let pink: Color
    private let purple: Color
    private let blue: Color
    let cardRadius: CGFloat = 14
    let surfaceRadius: CGFloat = 28
    /// The surface is drawn on the system glass material, under `surface` at `surfaceOpacity`.
    let isGlass: Bool
    let surfaceOpacity: Double
    let colorScheme: ColorScheme

    init(_ id: ThemeID, increasedContrast: Bool = false, reduceTransparency: Bool = false) {
        let palette = ThemePalette(id, increasedContrast: increasedContrast)
        // With Reduce Transparency glass is a solid surface, with solid fills on it.
        let glass = palette.surfaceOpacity < 1 && !reduceTransparency
        surface = Color(palette.surface)
        card = glass ? Color(palette.textPrimary).opacity(palette.cardWash) : Color(palette.card)
        control = glass ? Color(palette.textPrimary).opacity(palette.controlWash) : Color(palette.control)
        selection = glass ? Color(palette.textPrimary).opacity(palette.selectionWash) : Color(palette.selection)
        // A stroke of the card's own solid colour would show as an edge on glass.
        cardStroke = glass && palette.cardStroke == palette.card ? .clear : Color(palette.cardStroke)
        selectionStroke = palette.selectionStroke.map(Color.init)
        textPrimary = Color(palette.textPrimary)
        textSecondary = Color(palette.textSecondary)
        accent = Color(palette.accent)
        accentFill = Color(palette.accentFill)
        onAccent = Color(palette.onAccent)
        accentFillStroke = palette.accentFillStroke.map(Color.init)
        noteWash = palette.noteWash
        noteMarks = Dictionary(uniqueKeysWithValues: ThemeTint.allCases.map { ($0, Color(palette.noteMark($0))) })
        pink = Color(palette.tint(.pink))
        purple = Color(palette.tint(.purple))
        blue = Color(palette.tint(.blue))
        positive = Color(palette.positive)
        warning = Color(palette.warning)
        critical = Color(palette.critical)
        isGlass = glass
        surfaceOpacity = glass ? palette.surfaceOpacity : 1
        colorScheme = id == .white ? .light : .dark
    }

    /// The colour of a feature: see `ThemeTint`.
    func tint(_ tint: ThemeTint) -> Color {
        switch tint {
        case .yellow: accent
        case .green: positive
        case .orange: warning
        case .pink: pink
        case .purple: purple
        case .blue: blue
        }
    }

    /// The colour of a sticky note: see `ThemePalette.noteMark`.
    func noteMark(_ colour: ThemeTint) -> Color {
        noteMarks[colour] ?? tint(colour)
    }

    func color(for tint: AlertTint) -> Color {
        switch tint {
        case .neutral: textPrimary
        case .positive: positive
        case .warning: warning
        case .critical: critical
        case .pink: pink
        }
    }

    /// The stand-in desktop behind the settings window's theme previews: flat colours, so that
    /// glass has something to let through. Not part of any theme.
    enum PreviewDesktop {
        static let ground = Color(.sRGB, red: 0.36, green: 0.43, blue: 0.52)
        static let warm = Color(.sRGB, red: 0.93, green: 0.80, blue: 0.62)
        static let cool = Color(.sRGB, red: 0.55, green: 0.85, blue: 0.82)
    }

    /// Nothing smaller than 11 pt, which on macOS is `subheadline`.
    enum Fonts {
        static let clock = Font.system(size: 46, weight: .medium).monospacedDigit()
        static let clockAlone = Font.system(size: 60, weight: .medium).monospacedDigit()
        /// The AM or PM beside a clock.
        static let clockPeriod = Font.title3.weight(.semibold)
        /// The one large figure of a card or tab, such as time left.
        static let number = Font.system(size: 30, weight: .medium).monospacedDigit()
        /// The same figure where it has one digit more than there is room for.
        static let numberNarrow = Font.title.weight(.medium).monospacedDigit()
        static let title = Font.title3.weight(.semibold)
        static let emphasis = Font.body.weight(.semibold)
        static let body = Font.body
        static let detail = Font.subheadline
        static let detailEmphasis = Font.subheadline.weight(.medium)
        /// Condensed, so that `00:00` keeps clear of the edges of a 44 pt wing.
        static let pill = Font.subheadline.weight(.semibold).width(.condensed).monospacedDigit()
        static let icon = Font.system(size: 13, weight: .semibold)
        static let tab = Font.system(size: 14)
        static let tabSelected = Font.system(size: 14, weight: .bold)
    }

    enum Metrics {
        /// What a tab view fills. The surface's visible edges are 2 pt outside it, so content
        /// keeps `contentInset` from its sides.
        static let contentSize = SurfaceLayout.contentSize
        static let contentInset: CGFloat = 14
        /// Between the header row and the content.
        static let contentTop: CGFloat = 4
        static let cardSpacing: CGFloat = 8
        static let cardPadding: CGFloat = 12
        static let cardWidth: ClosedRange<CGFloat> = 120...260
        /// The height of the control row of a card on Home, so that neighbouring rows line up.
        static let cardControlHeight: CGFloat = 30
        static let surfaceTopRadius: (closed: CGFloat, expanded: CGFloat) = (8, 14)
        static let closedBottomRadius: CGFloat = 12
    }
}

extension Color {
    fileprivate nonisolated init(_ colour: ThemeColor) {
        self.init(.sRGB, red: colour.red, green: colour.green, blue: colour.blue)
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme(.black)
}
