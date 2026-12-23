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

/// The colours of one theme. For glass they are what sits on the material, and what
/// replaces it where there is none.
public struct ThemePalette: Equatable, Sendable {
    public let surface: ThemeColor
    public let card: ThemeColor
    public let cardStroke: ThemeColor
    /// The fill of a button or field on a card, and of the others beside a chosen one.
    public let control: ThemeColor
    /// The fill of the chosen one of a set, such as the selected tab.
    public let selection: ThemeColor
    /// A ring around it. Only Increase Contrast has one.
    public let selectionStroke: ThemeColor?
    public let textPrimary: ThemeColor
    public let textSecondary: ThemeColor
    public let accent: ThemeColor
    public let positive: ThemeColor
    public let warning: ThemeColor
    public let critical: ThemeColor
    /// How much of `surface` lies over the material. Below 1 only for glass.
    public let surfaceOpacity: Double
    /// On glass a darker fill cannot be told from the material, so a card, a control and a
    /// selection are washes of `textPrimary` at these strengths.
    public let cardWash: Double
    public let controlWash: Double
    public let selectionWash: Double

    public init(_ theme: ThemeID, increasedContrast: Bool = false) {
        let stronger = increasedContrast
        switch theme {
        case .black, .glass:
            let glass = theme == .glass
            surface = ThemeColor(0x000000)
            card = ThemeColor(0x1C1C1E)
            cardStroke = ThemeColor(stronger ? 0x8E8E93 : 0x2C2C2F)
            control = ThemeColor(stronger ? 0x3A3A3C : 0x1E1E1E)
            selection = ThemeColor(stronger ? 0x3A3A3C : 0x1C1C1E)
            selectionStroke = stronger ? ThemeColor(0xF5F5F7) : nil
            textPrimary = ThemeColor(stronger ? 0xFFFFFF : 0xF5F5F7)
            // What shows through glass lightens it, so its quieter colours start brighter.
            textSecondary = ThemeColor(glass ? (stronger ? 0xEBEBF0 : 0xCDCDD2) : (stronger ? 0xD1D1D6 : 0xA1A1A8))
            accent = ThemeColor(stronger ? 0xFFC27A : 0xFFB35C)
            positive = ThemeColor(stronger ? 0x4CE263 : 0x32D74B)
            warning = ThemeColor(stronger ? 0xFFE04D : 0xFFD60A)
            critical = ThemeColor(glass ? (stronger ? 0xFFB3AE : 0xFF9F99) : (stronger ? 0xFF8A84 : 0xFF6961))
            surfaceOpacity = glass ? (stronger ? 0.9 : 0.8) : 1
            cardWash = glass ? 0.08 : 0
            controlWash = glass ? (stronger ? 0.16 : 0.05) : 0
            selectionWash = glass ? (stronger ? 0.16 : 0.08) : 0
        case .white:
            surface = ThemeColor(0xFFFFFF)
            card = ThemeColor(0xF2F2F4)
            cardStroke = ThemeColor(stronger ? 0x6E6E73 : 0xE4E4E8)
            control = ThemeColor(stronger ? 0xDCDCE1 : 0xE9E9ED)
            selection = ThemeColor(stronger ? 0xE4E4E8 : 0xF2F2F4)
            selectionStroke = stronger ? ThemeColor(0x1D1D1F) : nil
            textPrimary = ThemeColor(stronger ? 0x000000 : 0x1D1D1F)
            textSecondary = ThemeColor(stronger ? 0x3A3A3F : 0x5C5C63)
            accent = ThemeColor(stronger ? 0x843E07 : 0xA8500A)
            positive = ThemeColor(stronger ? 0x125220 : 0x1B7331)
            warning = ThemeColor(stronger ? 0x614000 : 0x855600)
            critical = ThemeColor(stronger ? 0x9B1A13 : 0xC4261D)
            surfaceOpacity = 1
            cardWash = 0
            controlWash = 0
            selectionWash = 0
        }
    }
}
