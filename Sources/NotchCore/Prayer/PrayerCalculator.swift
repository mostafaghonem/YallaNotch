import Foundation
private import Adhan

/// One prayer at one moment, in the city the calculator was made for.
public struct PrayerMoment: Equatable, Sendable {
    public let prayer: Prayer
    public let date: Date
}

/// Prayer times for one city. The library's types stay private to this file.
public struct PrayerCalculator: Equatable, Sendable {
    private let city: PrayerCity
    private let method: PrayerMethod
    private let asr: AsrRule

    public init(city: PrayerCity, method: PrayerMethod = .egyptian, asr: AsrRule = .standard) {
        self.city = city
        self.method = method
        self.asr = asr
    }

    /// The six times of the city's day that contains the moment, in order. nil where the sun gives none.
    public func day(containing moment: Date) -> [PrayerMoment]? {
        let parts = calendar.dateComponents([.year, .month, .day], from: moment)
        guard let times = PrayerTimes(coordinates: coordinates, date: parts, calculationParameters: parameters) else {
            return nil
        }
        return [
            PrayerMoment(prayer: .fajr, date: times.fajr),
            PrayerMoment(prayer: .sunrise, date: times.sunrise),
            PrayerMoment(prayer: .dhuhr, date: times.dhuhr),
            PrayerMoment(prayer: .asr, date: times.asr),
            PrayerMoment(prayer: .maghrib, date: times.maghrib),
            PrayerMoment(prayer: .isha, date: times.isha),
        ]
    }

    /// The first prayer strictly after the moment. Never sunrise. After Isha it is tomorrow's Fajr.
    public func next(after moment: Date) -> PrayerMoment? {
        candidates(around: moment).filter { $0.date > moment }.min { $0.date < $1.date }
    }

    /// The last prayer at or before the moment. Never sunrise.
    public func latest(at moment: Date) -> PrayerMoment? {
        candidates(around: moment).filter { $0.date <= moment }.max { $0.date < $1.date }
    }

    /// Yesterday, today and tomorrow together, because in the north Isha can fall after midnight.
    private func candidates(around moment: Date) -> [PrayerMoment] {
        let calendar = calendar
        return [-1, 0, 1].flatMap { offset -> [PrayerMoment] in
            guard let other = calendar.date(byAdding: .day, value: offset, to: moment),
                let moments = day(containing: other)
            else { return [] }
            return moments.filter { $0.prayer.isPrayer }
        }
    }

    /// The day in the city's own zone, so that Cairo's clock changes fall on the right day.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        return calendar
    }

    private var coordinates: Coordinates {
        Coordinates(latitude: city.latitude, longitude: city.longitude)
    }

    /// The library's preset for the method, with the Asr rule and the high-latitude rule it recommends for the city.
    private var parameters: CalculationParameters {
        var parameters = libraryMethod.params
        parameters.madhab = asr == .hanafi ? .hanafi : .shafi
        parameters.highLatitudeRule = HighLatitudeRule.recommended(for: coordinates)
        return parameters
    }

    private var libraryMethod: CalculationMethod {
        switch method {
        case .egyptian: .egyptian
        case .ummAlQura: .ummAlQura
        case .muslimWorldLeague: .muslimWorldLeague
        case .karachi: .karachi
        case .dubai: .dubai
        case .kuwait: .kuwait
        case .qatar: .qatar
        case .turkey: .turkey
        case .singapore: .singapore
        case .northAmerica: .northAmerica
        }
    }
}
