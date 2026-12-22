import NotchCore
import SwiftUI

/// The look of one theme: colours and radii from here, fonts from `Theme.Fonts`, spacing from `Theme.Metrics`.
nonisolated struct Theme: Sendable {
    let surface: Color
    let card: Color
    let cardStroke: Color
    let textPrimary: Color
    let textSecondary: Color
    let accent: Color
    let positive: Color
    let warning: Color
    let critical: Color
    let cardRadius: CGFloat = 14
    let surfaceRadius: CGFloat = 28
    /// The surface is drawn with the system glass material, tinted with `surface`.
    let isGlass: Bool
    let colorScheme: ColorScheme

    init(_ id: ThemeID) {
        let palette = ThemePalette(id)
        surface = Color(palette.surface)
        // On glass a darker fill cannot be told from the material, so a card is a wash of light.
        card = id == .glass ? Color(palette.textPrimary).opacity(0.12) : Color(palette.card)
        cardStroke = Color(palette.cardStroke)
        textPrimary = Color(palette.textPrimary)
        textSecondary = Color(palette.textSecondary)
        accent = Color(palette.accent)
        positive = Color(palette.positive)
        warning = Color(palette.warning)
        critical = Color(palette.critical)
        isGlass = id == .glass
        colorScheme = id == .white ? .light : .dark
    }

    func color(for tint: AlertTint) -> Color {
        switch tint {
        case .neutral: textPrimary
        case .positive: positive
        case .warning: warning
        case .critical: critical
        }
    }

    /// Nothing smaller than 11 pt, which on macOS is `subheadline`.
    enum Fonts {
        static let clock = Font.system(size: 46, weight: .medium).monospacedDigit()
        static let clockAlone = Font.system(size: 60, weight: .medium).monospacedDigit()
        /// The AM or PM beside a clock.
        static let clockPeriod = Font.title3.weight(.semibold)
        /// The one large figure of a card or tab, such as time left.
        static let number = Font.system(size: 30, weight: .medium).monospacedDigit()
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
        static let contentSize = CGSize(width: 648, height: 132)
        static let contentInset: CGFloat = 14
        /// Between the header row and the content.
        static let contentTop: CGFloat = 4
        static let cardSpacing: CGFloat = 8
        static let cardPadding: CGFloat = 12
        static let cardWidth: ClosedRange<CGFloat> = 120...220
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
