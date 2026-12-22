import Foundation
import Testing

@testable import NotchCore

private func zoned(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
    return calendar
}

/// A moment at a wall-clock time in the city's own time zone.
private func local(_ city: PrayerCity, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    return zoned(city.timeZoneID).date(from: parts) ?? .distantPast
}

/// A clock time as minutes after midnight, so that times can be compared with a tolerance.
private func clock(_ hour: Int, _ minute: Int) -> Int { hour * 60 + minute }

/// The city's local clock time of a moment, as minutes after midnight.
private func minutes(_ moment: Date, in city: PrayerCity) -> Int {
    let parts = zoned(city.timeZoneID).dateComponents([.hour, .minute], from: moment)
    return clock(parts.hour ?? 0, parts.minute ?? 0)
}

/// Each prayer given must be within two minutes of its expected local time.
private func check(_ moments: [PrayerMoment]?, _ expected: [Prayer: Int], in city: PrayerCity) {
    guard let moments else {
        Issue.record("no times for \(city.id)")
        return
    }
    for moment in moments {
        guard let want = expected[moment.prayer] else { continue }
        let got = minutes(moment.date, in: city)
        #expect(abs(got - want) <= 2, "\(city.id) \(moment.prayer): \(got) minutes, expected \(want)")
    }
}

private func rises(_ moments: [PrayerMoment]) -> Bool {
    zip(moments, moments.dropFirst()).allSatisfy { $0.date < $1.date }
}

private func prayer(_ prayer: Prayer, in moments: [PrayerMoment]?) -> PrayerMoment? {
    moments?.first { $0.prayer == prayer }
}

struct PrayerCalculatorTests {
    private let cairo = PrayerCity.cairo

    @Test func cairoWinterDayWithEgyptianMethod() {
        let day = PrayerCalculator(city: cairo).day(containing: local(cairo, 2026, 12, 22))
        check(
            day,
            [
                .fajr: clock(5, 14), .sunrise: clock(6, 47), .dhuhr: clock(11, 54),
                .asr: clock(14, 41), .maghrib: clock(17, 0), .isha: clock(18, 23),
            ], in: cairo)
    }

    @Test func cairoSummerDayWithEgyptianMethod() {
        let day = PrayerCalculator(city: cairo).day(containing: local(cairo, 2027, 6, 21))
        check(
            day,
            [
                .fajr: clock(4, 8), .sunrise: clock(5, 54), .dhuhr: clock(12, 57),
                .asr: clock(16, 32), .maghrib: clock(19, 59), .isha: clock(21, 33),
            ], in: cairo)
    }

    @Test func hanafiAsrIsLaterThanStandardOnTheSameDay() {
        let day = local(cairo, 2026, 12, 22)
        let hanafi = PrayerCalculator(city: cairo, asr: .hanafi).day(containing: day)
        let standard = PrayerCalculator(city: cairo, asr: .standard).day(containing: day)
        check(hanafi.map { $0.filter { $0.prayer == .asr } }, [.asr: clock(15, 23)], in: cairo)
        #expect(prayer(.asr, in: hanafi)!.date > prayer(.asr, in: standard)!.date)
    }

    @Test func everyMethodGivesCairoATimetable() {
        for method in PrayerMethod.allCases {
            let day = PrayerCalculator(city: cairo, method: method).day(containing: local(cairo, 2027, 3, 21))
            #expect(day?.count == 6, "\(method) gives no six times for Cairo")
        }
    }

    @Test func meccaWithUmmAlQuraOnEquinox() throws {
        let mecca = try #require(PrayerCity.city(id: "mecca"))
        let day = PrayerCalculator(city: mecca, method: .ummAlQura).day(containing: local(mecca, 2027, 3, 21))
        check(
            day,
            [
                .fajr: clock(5, 8), .sunrise: clock(6, 24), .dhuhr: clock(12, 28),
                .asr: clock(15, 52), .maghrib: clock(18, 32), .isha: clock(20, 2),
            ], in: mecca)
    }

    @Test func afterIshaComesTomorrowsFajr() throws {
        let calculator = PrayerCalculator(city: cairo)
        let isha = try #require(prayer(.isha, in: calculator.day(containing: local(cairo, 2026, 12, 22))))
        let fajr = try #require(prayer(.fajr, in: calculator.day(containing: local(cairo, 2026, 12, 23))))
        #expect(calculator.next(after: isha.date) == fajr)
    }

    @Test func betweenFajrAndSunriseComesDhuhr() throws {
        let calculator = PrayerCalculator(city: cairo)
        let day = try #require(calculator.day(containing: local(cairo, 2026, 12, 22)))
        let fajr = try #require(prayer(.fajr, in: day))
        let moment = fajr.date.addingTimeInterval(60)
        #expect(calculator.next(after: moment)?.prayer == .dhuhr)
        #expect(calculator.latest(at: moment)?.prayer == .fajr)
    }

    @Test func exactlyAtAPrayerTimeNextIsTheFollowingOneAndLatestIsThatOne() throws {
        let calculator = PrayerCalculator(city: cairo)
        let day = try #require(calculator.day(containing: local(cairo, 2026, 12, 22)))
        let dhuhr = try #require(prayer(.dhuhr, in: day))
        #expect(calculator.next(after: dhuhr.date)?.prayer == .asr)
        #expect(calculator.latest(at: dhuhr.date) == dhuhr)
    }

    @Test(arguments: [(4, 30), (10, 29)])
    func clockChangeDaysHaveSixRisingTimesOnThatDay(month: Int, day: Int) throws {
        let moments = try #require(PrayerCalculator(city: cairo).day(containing: local(cairo, 2027, month, day)))
        #expect(moments.count == 6)
        #expect(rises(moments))
        for moment in moments {
            let parts = zoned(cairo.timeZoneID).dateComponents([.month, .day], from: moment.date)
            #expect(parts.month == month && parts.day == day, "\(moment.prayer) falls outside \(month)/\(day)")
        }
    }

    @Test(arguments: PrayerCity.all)
    func everyCityHasRisingTimesDhuhrAtNoonAndConsistentNextAndLatest(city: PrayerCity) {
        let calculator = PrayerCalculator(city: city)
        for (month, day) in [(3, 21), (6, 21), (9, 21), (12, 21)] {
            let noon = local(city, 2027, month, day)
            guard let moments = calculator.day(containing: noon) else {
                Issue.record("\(city.id) has no day on \(month)/\(day)")
                continue
            }
            #expect(rises(moments), "\(city.id) \(month)/\(day) times do not rise")
            if let dhuhr = prayer(.dhuhr, in: moments) {
                let minute = minutes(dhuhr.date, in: city)
                // Madrid is far west in its zone: its summer noon is at 14:18.
                #expect((675...870).contains(minute), "\(city.id) \(month)/\(day) Dhuhr at \(minute) minutes")
            }
            guard let next = calculator.next(after: noon), let latest = calculator.latest(at: noon) else {
                Issue.record("\(city.id) \(month)/\(day) has no next or latest prayer at noon")
                continue
            }
            #expect(latest.date <= noon && noon < next.date, "\(city.id) \(month)/\(day) next and latest disagree")
            #expect(calculator.next(after: latest.date) == next, "\(city.id) \(month)/\(day) next is not after latest")
        }
    }

    /// A made-up city at 47.9 N and 20 W in Paris's zone, where Isha falls after midnight.
    /// Without yesterday in the search, `latest` would miss the Isha that ends the day before.
    @Test func lateIshaAfterMidnightIsFoundFromTheNextDay() throws {
        let west = PrayerCity(
            id: "far-west", country: "FR", latitude: 47.9, longitude: -20, timeZoneID: "Europe/Paris")
        let calculator = PrayerCalculator(city: west)
        let june21 = try #require(calculator.day(containing: local(west, 2027, 6, 21)))
        let isha = try #require(prayer(.isha, in: june21))
        let isoDay = zoned(west.timeZoneID).dateComponents([.day], from: isha.date).day
        try #require(isoDay == 22, "Isha should fall after midnight, on 22 June")
        let moment = local(west, 2027, 6, 22, 0, 30)
        #expect(calculator.next(after: moment) == isha)
        #expect(calculator.latest(at: moment)?.prayer == .maghrib)
    }
}
