import Foundation

/// The five daily prayers and sunrise, which marks the end of Fajr but is not a prayer.
public enum Prayer: String, CaseIterable, Codable, Sendable {
    case fajr
    case sunrise
    case dhuhr
    case asr
    case maghrib
    case isha

    /// False only for sunrise, which the app shows but never counts as the next prayer.
    public var isPrayer: Bool { self != .sunrise }
}

/// The calculation methods the app offers, each mapped to the library's preset in `PrayerCalculator`.
public enum PrayerMethod: String, CaseIterable, Codable, Sendable {
    case egyptian
    case ummAlQura
    case muslimWorldLeague
    case karachi
    case dubai
    case kuwait
    case qatar
    case turkey
    case singapore
    case northAmerica
}

/// How Asr's shadow is measured: the standard rule, or the Hanafi rule that makes Asr later.
public enum AsrRule: String, CaseIterable, Codable, Sendable {
    case standard
    case hanafi
}
