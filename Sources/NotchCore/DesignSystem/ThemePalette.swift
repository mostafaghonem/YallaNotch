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
    public let textPrimary: ThemeColor
    public let textSecondary: ThemeColor
    public let accent: ThemeColor
    public let positive: ThemeColor
    public let warning: ThemeColor
    public let critical: ThemeColor

    public init(_ theme: ThemeID) {
        switch theme {
        case .black, .glass:
            surface = ThemeColor(0x000000)
            card = ThemeColor(0x1C1C1E)
            cardStroke = ThemeColor(0x2C2C2F)
            textPrimary = ThemeColor(0xF5F5F7)
            textSecondary = ThemeColor(0xA1A1A8)
            accent = ThemeColor(0xFFB35C)
            positive = ThemeColor(0x32D74B)
            warning = ThemeColor(0xFFD60A)
            critical = ThemeColor(0xFF6961)
        case .white:
            surface = ThemeColor(0xFFFFFF)
            card = ThemeColor(0xF2F2F4)
            cardStroke = ThemeColor(0xE4E4E8)
            textPrimary = ThemeColor(0x1D1D1F)
            textSecondary = ThemeColor(0x5C5C63)
            accent = ThemeColor(0xA8500A)
            positive = ThemeColor(0x1B7331)
            warning = ThemeColor(0x855600)
            critical = ThemeColor(0xC4261D)
        }
    }
}
