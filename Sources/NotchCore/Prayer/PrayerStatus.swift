import Foundation

/// What there is to show at one moment, and when that next changes.
public struct PrayerStatus: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let moment: PrayerMoment
        /// Its time has come.
        public let isPast: Bool
        public let isNext: Bool
        /// The next prayer is on the city's following day, and stands in the place of today's.
        public let isTomorrow: Bool
    }

    /// The six times of the day, or nil where the sun gives none.
    public let rows: [Row]?
    /// The last prayer whose time has come, looked for today and then yesterday, nil on a day without times.
    public let previous: PrayerMoment?
    /// The next prayer, nil on a day without times.
    public let next: PrayerMoment?
    /// The first moment after this one at which anything here, the pill or the words of the
    /// countdown's unit changes.
    public let nextChange: Date

    public init(calculator: PrayerCalculator, city: PrayerCity, at now: Date) {
        // Nil on a day without times, as the next prayer is, even when yesterday had some.
        previous = calculator.day(containing: now) == nil ? nil : calculator.latest(at: now)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let today = calendar.dateInterval(of: .day, for: now)
        let endOfDay = today?.end ?? now.addingTimeInterval(3600)
        // In the north yesterday's Isha can still be to come after midnight: yesterday stays.
        var day = calendar.date(byAdding: .day, value: -1, to: now)
            .flatMap(calculator.day(containing:))
        if day?.contains(where: { $0.prayer.isPrayer && $0.date > now }) != true {
            day = calculator.day(containing: now)
        }
        guard var moments = day, let next = calculator.next(after: now) else {
            rows = nil
            self.next = nil
            nextChange = endOfDay
            return
        }
        // After Isha the next prayer is not among the day's: it takes its namesake's place.
        var replaced: Int?
        if !moments.contains(next), let index = moments.firstIndex(where: { $0.prayer == next.prayer }) {
            moments[index] = next
            replaced = index
        }
        rows = moments.enumerated().map { index, moment in
            Row(
                moment: moment, isPast: moment.date <= now, isNext: moment == next,
                isTomorrow: index == replaced && next.date >= endOfDay)
        }
        self.next = next
        let changes = [next.date.addingTimeInterval(-3600), next.date.addingTimeInterval(-1800), next.date]
            + moments.map(\.date) + [endOfDay]
        nextChange = changes.filter { $0 > now }.min() ?? endOfDay
    }

    /// The part of the time from `previous` to `next` still to come at `now`, from 1 right after the
    /// earlier prayer to 0 at the later one. Clamped, because a clock set back or forward can put `now` outside.
    public func share(at now: Date) -> Double? {
        guard let previous, let next, previous.date < next.date else { return nil }
        let span = next.date.timeIntervalSince(previous.date)
        return min(1, max(0, next.date.timeIntervalSince(now) / span))
    }
}
