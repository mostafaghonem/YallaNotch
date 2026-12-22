import Foundation

/// When the closed notch shows the countdown.
public enum PrayerPillSetting: String, CaseIterable, Sendable {
    case last30
    case always

    public func shows(secondsLeft: Int) -> Bool {
        switch self {
        case .last30: secondsLeft > 0 && secondsLeft <= 1800
        case .always: true
        }
    }
}

/// What is played at a prayer's time.
public enum PrayerSound: Equatable, Sendable {
    /// A short system sound.
    case standard
    /// The user's own file, and the name it had when chosen.
    case file(bookmark: Data, name: String)
    case silent
}

/// The city list's three parts.
public enum PrayerCityGroup: String, CaseIterable, Sendable {
    case egypt
    case arabWorld
    case elsewhere

    private static let arabCountries: Set<String> = [
        "AE", "BH", "DJ", "DZ", "IQ", "JO", "KM", "KW", "LB", "LY", "MA", "MR", "OM", "PS", "QA", "SA", "SD",
        "SO", "SY", "TN", "YE",
    ]

    public init(country: String) {
        self = country == "EG" ? .egypt : Self.arabCountries.contains(country) ? .arabWorld : .elsewhere
    }

    /// Each part that has cities, in order, its cities sorted by the names `name` gives them.
    public static func grouped(
        _ cities: [PrayerCity], locale: Locale, name: (PrayerCity) -> String
    ) -> [(group: PrayerCityGroup, cities: [PrayerCity])] {
        let sorted = cities.map { (city: $0, name: name($0)) }
            .sorted { $0.name.compare($1.name, options: .caseInsensitive, locale: locale) == .orderedAscending }
            .map(\.city)
        return allCases.compactMap { group in
            let members = sorted.filter { PrayerCityGroup(country: $0.country) == group }
            return members.isEmpty ? nil : (group, members)
        }
    }
}
