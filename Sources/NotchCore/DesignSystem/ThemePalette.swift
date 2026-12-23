import Foundation

/// An opaque sRGB colour, and the WCAG arithmetic on it.
public struct ThemeColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    private init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// This colour laid at `opacity` over `backdrop`, blended channel by channel in sRGB.
    public func over(_ backdrop: ThemeColor, opacity: Double) -> ThemeColor {
        func blend(_ top: Double, _ bottom: Double) -> Double { bottom + (top - bottom) * opacity }
        return ThemeColor(
            red: blend(red, backdrop.red), green: blend(green, backdrop.green), blue: blend(blue, backdrop.blue))
    }

    public func contrast(with other: ThemeColor) -> Double {
        let lighter = max(luminance, other.luminance)
        let darker = min(luminance, other.luminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private var luminance: Double {
        0.2126 * Self.linear(red) + 0.7152 * Self.linear(green) + 0.0722 * Self.linear(blue)
    }

    private static func linear(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}

/// The colour of a feature: of its own figure, progress or state, never decoration.
public enum ThemeTint: String, CaseIterable, Sendable {
    case yellow, green, orange, pink, purple, blue
}

/// The colours of one theme. For glass they are what sits on the material, and what
/// replaces it where there is none.
public struct ThemePalette: Equatable, Sendable {
    public let surface: ThemeColor
    public let card: ThemeColor
    /// The edge of a card. The colour of the card where there is none to be seen.
    public let cardStroke: ThemeColor
    /// The fill of a button or field on a card, and of the others beside a chosen one.
    public let control: ThemeColor
    /// The fill of the chosen one of a set, such as the selected tab.
    public let selection: ThemeColor
    /// A ring around it. Only Increase Contrast has one.
    public let selectionStroke: ThemeColor?
    public let textPrimary: ThemeColor
    public let textSecondary: ThemeColor
    /// The accent as text, a symbol, a focus ring or an outline.
    public let accent: ThemeColor
    /// The accent as a fill, and the text on it.
    public let accentFill: ThemeColor
    public let onAccent: ThemeColor
    /// The edge of an accent fill, where the fill alone cannot be told from what is under it.
    public let accentFillStroke: ThemeColor?
    /// Also the green of `tint(_:)`.
    public let positive: ThemeColor
    /// Also the orange of `tint(_:)`.
    public let warning: ThemeColor
    public let critical: ThemeColor
    /// How much of `surface` lies over the material. Below 1 only for glass.
    public let surfaceOpacity: Double
    /// On glass a darker fill cannot be told from the material, so a card, a control and a
    /// selection are washes of `textPrimary` at these strengths.
    public let cardWash: Double
    public let controlWash: Double
    public let selectionWash: Double

    /// How much of its colour is laid over a card to make the page of a sticky note.
    public let noteWash: Double

    /// The colour of a sticky note: of its edge, its dot and, washed out, its page. Yellow is the
    /// owner's yellow in every theme, as a note is a fill and not text.
    public func noteMark(_ colour: ThemeTint) -> ThemeColor {
        colour == .yellow ? accentFill : tint(colour)
    }

    private let pink: ThemeColor
    private let purple: ThemeColor
    private let blue: ThemeColor

    public func tint(_ tint: ThemeTint) -> ThemeColor {
        switch tint {
        case .yellow: accent
        case .green: positive
        case .orange: warning
        case .pink: pink
        case .purple: purple
        case .blue: blue
        }
    }

    public init(_ theme: ThemeID, increasedContrast: Bool = false) {
        let stronger = increasedContrast
        /// What shows through glass lightens it, so there the quieter colours start brighter.
        func pick(_ black: UInt32, _ blackStronger: UInt32, glass: UInt32, _ glassStronger: UInt32) -> ThemeColor {
            if theme == .glass { return ThemeColor(stronger ? glassStronger : glass) }
            return ThemeColor(stronger ? blackStronger : black)
        }
        let yellow = ThemeColor(0xFFFF39)
        switch theme {
        case .black, .glass:
            let glass = theme == .glass
            surface = ThemeColor(0x000000)
            card = ThemeColor(0x121212)
            cardStroke = ThemeColor(stronger ? 0x8E8E93 : 0x121212)
            control = ThemeColor(stronger ? 0x3A3A3C : 0x1E1E1E)
            selection = ThemeColor(stronger ? 0x3A3A3C : 0x2A2A2A)
            selectionStroke = stronger ? ThemeColor(0xF5F5F7) : nil
            textPrimary = ThemeColor(stronger ? 0xFFFFFF : 0xF5F5F7)
            textSecondary = pick(0xA1A1A8, 0xD1D1D6, glass: 0xCDCDD2, 0xEBEBF0)
            accent = yellow
            accentFill = yellow
            onAccent = ThemeColor(stronger ? 0x000000 : 0x121212)
            accentFillStroke = nil
            positive = pick(0x1ACB58, 0x4CE263, glass: 0x3DDC75, 0x66EA93)
            warning = pick(0xFF9228, 0xFFB066, glass: 0xFFAC5C, 0xFFC285)
            critical = pick(0xFF6961, 0xFF8A84, glass: 0xFF9F99, 0xFFB3AE)
            pink = pick(0xFF5E92, 0xFF8AB0, glass: 0xFFA3C0, 0xFFBDD3)
            // Under 4.5:1 on a control or a selection: for the surface and a card.
            purple = pick(0xB752EA, 0xD596F5, glass: 0xDCAEF8, 0xE6C4FA)
            blue = pick(0x4DA3FF, 0x80BDFF, glass: 0x99CAFF, 0xB8DAFF)
            surfaceOpacity = glass ? (stronger ? 0.9 : 0.8) : 1
            cardWash = glass ? 0.08 : 0
            controlWash = glass ? (stronger ? 0.16 : 0.03) : 0
            selectionWash = glass ? (stronger ? 0.16 : 0.08) : 0
            noteWash = glass ? 0.05 : 0.08
        case .white:
            surface = ThemeColor(0xFFFFFF)
            card = ThemeColor(0xF2F2F4)
            cardStroke = ThemeColor(stronger ? 0x6E6E73 : 0xE4E4E8)
            // White, so that it stands on a card. On the surface only its label shows.
            control = ThemeColor(0xFFFFFF)
            selection = ThemeColor(stronger ? 0xDADAE0 : 0xE4E4E9)
            selectionStroke = stronger ? ThemeColor(0x1D1D1F) : nil
            textPrimary = ThemeColor(stronger ? 0x000000 : 0x1D1D1F)
            textSecondary = ThemeColor(stronger ? 0x3A3A3F : 0x5C5C63)
            // Yellow cannot be read on white, so as text it is an olive.
            accent = ThemeColor(stronger ? 0x4A4000 : 0x6B5D00)
            accentFill = yellow
            onAccent = ThemeColor(stronger ? 0x000000 : 0x1D1D1F)
            accentFillStroke = accent
            positive = ThemeColor(stronger ? 0x0F481B : 0x176A2C)
            warning = ThemeColor(stronger ? 0x6A3200 : 0x8F4600)
            critical = ThemeColor(stronger ? 0x9B1A13 : 0xC4261D)
            pink = ThemeColor(stronger ? 0x7D0A36 : 0xA8124F)
            purple = ThemeColor(stronger ? 0x551078 : 0x7B1FA8)
            blue = ThemeColor(stronger ? 0x063D7A : 0x0A57AD)
            surfaceOpacity = 1
            cardWash = 0
            controlWash = 0
            selectionWash = 0
            noteWash = stronger ? 0.14 : 0.12
        }
    }
}
