import Foundation
import Testing

@testable import NotchCore

private let cairo = PrayerCity.cairo

/// A moment at a wall-clock time in the city's own zone.
private func at(_ city: PrayerCity, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = city.timeZone
    let parts = DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute, second: second)
    return calendar.date(from: parts) ?? .distantPast
}

private func calculator(
    _ city: PrayerCity = cairo, method: PrayerMethod = .egyptian, asr: AsrRule = .standard
) -> PrayerCalculator {
    PrayerCalculator(city: city, method: method, asr: asr)
}

private func time(_ prayer: Prayer, _ month: Int, _ day: Int, _ calc: PrayerCalculator = calculator()) -> Date {
    calc.day(containing: at(cairo, month, day, 12))?.first { $0.prayer == prayer }?.date ?? .distantPast
}

/// A watch that has looked once, at `start`.
private func watching(from start: Date, _ calc: PrayerCalculator = calculator()) -> PrayerWatch {
    var watch = PrayerWatch()
    _ = watch.due(calc, at: start)
    return watch
}

/// Where Isha follows midnight in summer.
private let north = PrayerCity(
    id: "reykjavik", country: "IS", latitude: 64.15, longitude: -21.94, timeZoneID: "Atlantic/Reykjavik")

/// The far north, where the sun gives no times in December.
private let svalbard = PrayerCity(
    id: "svalbard", country: "NO", latitude: 78.22, longitude: 15.65, timeZoneID: "Arctic/Longyearbyen")

struct PrayerWatchTests {
    @Test func announcesAPrayerAsItComesOnce() {
        let asr = time(.asr, 12, 22)
        var watch = watching(from: asr - 600)
        #expect(watch.due(calculator(), at: asr - 1) == nil)
        #expect(watch.due(calculator(), at: asr)?.prayer == .asr)
        #expect(watch.due(calculator(), at: asr + 1) == nil)
    }

    @Test func announcesNothingOldAfterLaunch() {
        var watch = PrayerWatch()
        #expect(watch.due(calculator(), at: time(.asr, 12, 22) + 1) == nil)
        #expect(watch.due(calculator(), at: time(.asr, 12, 22) + 2) == nil)
    }

    @Test func afterSleepAnnouncesOnlyWhatBeganAtMostTenMinutesAgo() {
        let asr = time(.asr, 12, 22)
        var woke = watching(from: asr - 3600)
        #expect(woke.due(calculator(), at: asr + 600)?.prayer == .asr)
        var late = watching(from: asr - 3600)
        #expect(late.due(calculator(), at: asr + 601) == nil)
    }

    @Test func afterADayAsleepAnnouncesOnlyTheLatest() {
        var watch = watching(from: time(.fajr, 12, 22) - 60)
        #expect(watch.due(calculator(), at: time(.maghrib, 12, 23) + 60) == PrayerMoment(
            prayer: .maghrib, date: time(.maghrib, 12, 23)))
    }

    @Test func neverAnnouncesSunrise() {
        let sunrise = time(.sunrise, 12, 22)
        var watch = watching(from: sunrise - 60)
        #expect(watch.due(calculator(), at: sunrise) == nil)
    }

    @Test func aClockSetBackDoesNotRepeatAPrayer() {
        let asr = time(.asr, 12, 22)
        var watch = watching(from: asr - 60)
        #expect(watch.due(calculator(), at: asr) != nil)
        #expect(watch.due(calculator(), at: asr - 120) == nil)
        #expect(watch.due(calculator(), at: asr) == nil)
    }

    @Test func aClockThatWasAheadDoesNotMuteTheWatch() {
        let asr = time(.asr, 12, 22)
        var watch = watching(from: asr + 30 * 86400)
        #expect(watch.due(calculator(), at: asr - 60) == nil)
        #expect(watch.due(calculator(), at: asr)?.prayer == .asr)
    }

    @Test func aPrayerAnnouncedWhileTheClockWasAheadIsAnnouncedAtItsRealTime() {
        let maghrib = time(.maghrib, 12, 22)
        var watch = watching(from: maghrib - 3 * 3600)
        // The clock is set forward to the prayer, then back.
        #expect(watch.due(calculator(), at: maghrib + 5) != nil)
        #expect(watch.due(calculator(), at: maghrib - 3 * 3600) == nil)
        #expect(watch.due(calculator(), at: maghrib)?.prayer == .maghrib)
    }

    @Test func aClockSetForwardPastAPrayerAnnouncesItOnlyWhileFresh() {
        var watch = watching(from: time(.dhuhr, 12, 22) + 60)
        #expect(watch.due(calculator(), at: time(.asr, 12, 22) + 3000) == nil)
    }

    @Test(arguments: [PrayerMethod.muslimWorldLeague, .ummAlQura, .dubai, .kuwait])
    func changingTheMethodInTheMinuteOfAPrayerAnnouncesNothingTwice(method: PrayerMethod) {
        for prayer in [Prayer.fajr, .dhuhr, .asr, .maghrib, .isha] {
            let first = time(prayer, 12, 22)
            var watch = watching(from: first - 60)
            #expect(watch.due(calculator(), at: first) != nil)
            let changed = calculator(method: method)
            var again: [PrayerMoment] = []
            for step in 0..<180 {
                if let moment = watch.due(changed, at: first + Double(step) * 60) { again.append(moment) }
            }
            #expect(!again.contains { $0.prayer == prayer }, "\(method) repeated \(prayer)")
        }
    }

    @Test func changingTheAsrRuleAfterAsrDoesNotRepeatIt() {
        let asr = time(.asr, 12, 22)
        var watch = watching(from: asr - 60)
        #expect(watch.due(calculator(), at: asr) != nil)
        let hanafi = calculator(asr: .hanafi)
        let later = time(.asr, 12, 22, hanafi)
        #expect(watch.due(hanafi, at: asr + 30) == nil)
        #expect(watch.due(hanafi, at: later) == nil)
        // The next day is another prayer.
        #expect(watch.due(hanafi, at: time(.asr, 12, 23, hanafi))?.prayer == .asr)
    }

    @Test func aChangedCityAnnouncesNothingFromThePast() {
        let asr = time(.asr, 12, 22)
        var watch = watching(from: asr - 3600)
        let mecca = calculator(PrayerCity.city(id: "mecca") ?? cairo)
        // Mecca's Asr is some minutes before this moment, and Cairo's has not come.
        let meccaAsr = mecca.latest(at: asr - 300)
        #expect(watch.due(mecca, at: (meccaAsr?.date ?? asr) + 60) == nil)
    }

    @Test func aPrayerDueJustBeforeAChangeIsStillAnnounced() {
        let asr = time(.asr, 12, 22)
        var watch = watching(from: asr - 60)
        #expect(watch.due(calculator(asr: .hanafi), at: asr + 1)?.date == asr)
    }

    @Test func announcesIshaThatFollowsMidnight() {
        let calc = calculator(north, method: .muslimWorldLeague)
        guard let isha = calc.day(containing: at(north, 6, 20, 12))?.last else {
            Issue.record("no times")
            return
        }
        var watch = watching(from: isha.date - 120, calc)
        #expect(watch.due(calc, at: isha.date) == isha)
        #expect(watch.due(calc, at: isha.date + 1) == nil)
    }

    @Test func aDayWithoutTimesAnnouncesNothing() {
        var watch = watching(from: at(svalbard, 12, 21, 12), calculator(svalbard))
        #expect(watch.due(calculator(svalbard), at: at(svalbard, 12, 22, 12)) == nil)
    }

    @Test(arguments: [(4, 23), (4, 24), (10, 29), (10, 30)])
    func egyptsHourChangeGivesEachPrayerOnce(month: Int, day: Int) {
        let calc = calculator()
        var watch = watching(from: at(cairo, month, day - 1, 22), calc)
        var seen: [Prayer] = []
        var now = at(cairo, month, day - 1, 22)
        while now < at(cairo, month, day, 22) {
            if let moment = watch.due(calc, at: now) { seen.append(moment.prayer) }
            now += 60
        }
        #expect(seen == [.fajr, .dhuhr, .asr, .maghrib, .isha])
    }
}

struct PrayerStatusTests {
    private func status(_ now: Date, _ calc: PrayerCalculator = calculator(), _ city: PrayerCity = cairo) -> PrayerStatus {
        PrayerStatus(calculator: calc, city: city, at: now)
    }

    @Test func marksPastAndNext() {
        let status = status(time(.dhuhr, 12, 22) + 60)
        #expect(status.rows?.map(\.moment.prayer) == Prayer.allCases)
        #expect(status.rows?.map(\.isPast) == [true, true, true, false, false, false])
        #expect(status.rows?.map(\.isNext) == [false, false, false, true, false, false])
        #expect(status.next?.prayer == .asr)
    }

    @Test func sunriseIsNeverNext() {
        #expect(status(time(.fajr, 12, 22) + 60).next?.prayer == .dhuhr)
    }

    @Test func afterIshaTheFajrRowIsTomorrows() {
        let status = status(time(.isha, 12, 22) + 60)
        #expect(status.next == PrayerMoment(prayer: .fajr, date: time(.fajr, 12, 23)))
        let fajr = status.rows?.first
        #expect(fajr?.moment.date == time(.fajr, 12, 23))
        #expect(fajr?.isNext == true && fajr?.isTomorrow == true && fajr?.isPast == false)
        #expect(status.rows?.dropFirst().allSatisfy { $0.isPast && !$0.isNext } == true)
    }

    @Test func beforeFajrNothingIsTomorrows() {
        let status = status(at(cairo, 12, 22, 2))
        #expect(status.next?.date == time(.fajr, 12, 22))
        #expect(status.rows?.contains { $0.isTomorrow || $0.isPast } == false)
    }

    @Test func showsYesterdayUntilItsLateIshaHasPassed() throws {
        let west = PrayerCity(
            id: "far-west", country: "FR", latitude: 47.9, longitude: -20, timeZoneID: "Europe/Paris")
        let calc = calculator(west)
        let june21 = try #require(calc.day(containing: at(west, 6, 21, 12)))
        let june22 = try #require(calc.day(containing: at(west, 6, 22, 12)))
        let isha = try #require(june21.last)
        let moment = at(west, 6, 22, 0, 30)
        try #require(isha.date > moment, "the fixture needs yesterday's Isha still to come")

        let before = status(moment, calc, west)
        #expect(before.rows?.map(\.moment) == june21)
        #expect(before.rows?.last?.isNext == true && before.rows?.last?.isTomorrow == false)
        #expect(before.next == isha)
        // Nearly two hours off at 00:30, so the next change is the last hour's start, then Isha itself.
        #expect(before.nextChange == isha.date - 3600)
        #expect(status(isha.date - 60, calc, west).nextChange == isha.date)
        #expect(status(isha.date + 1, calc, west).rows?.map(\.moment) == june22)
    }

    @Test func aDayWithoutTimesSaysSo() {
        let status = status(at(svalbard, 12, 22, 12), calculator(svalbard), svalbard)
        #expect(status.rows == nil && status.next == nil)
        #expect(status.nextChange == at(svalbard, 12, 23, 0))
    }

    @Test func changesAtAnHourAndHalfAnHourBeforeAndAtThePrayer() {
        let asr = time(.asr, 12, 22)
        let start = time(.dhuhr, 12, 22) + 60
        #expect(status(start).nextChange == asr - 3600)
        #expect(status(asr - 3600).nextChange == asr - 1800)
        #expect(status(asr - 1800).nextChange == asr)
        #expect(status(asr).nextChange == time(.maghrib, 12, 22) - 3600)
    }

    @Test func changesAtSunriseAndAtTheCitysMidnight() {
        #expect(status(time(.fajr, 12, 22) + 1).nextChange == time(.sunrise, 12, 22))
        #expect(status(time(.isha, 12, 22) + 1).nextChange == at(cairo, 12, 23, 0))
    }
}

struct PrayerCountdownTests {
    private let target = Date(timeIntervalSince1970: 1_000_000)

    private func countdown(_ before: TimeInterval) -> PrayerCountdown {
        PrayerCountdown(until: target, from: target - before)
    }

    @Test func isHoursAndMinutesRoundedUpAndSecondsInTheLastHour() {
        #expect(countdown(2 * 3600 + 14 * 60) == .hours(2, 14))
        #expect(countdown(2 * 3600 + 13 * 60 + 1) == .hours(2, 14))
        #expect(countdown(3600) == .hours(1, 0))
        #expect(countdown(3599) == .seconds(3599))
        #expect(countdown(59.2) == .seconds(60))
        #expect(countdown(0) == .seconds(0))
        #expect(countdown(-5) == .seconds(0))
    }

    @Test(arguments: [7200.0, 3661, 3660, 3600, 3599, 61.5, 1])
    func theNextTickIsWhenTheWordsChange(before: TimeInterval) {
        let now = target - before
        guard let next = PrayerCountdown.nextChange(after: now, until: target) else {
            Issue.record("no tick")
            return
        }
        #expect(next > now)
        #expect(PrayerCountdown(until: target, from: next - 0.01) == countdown(before))
        #expect(PrayerCountdown(until: target, from: next) != countdown(before))
    }

    @Test func knowsTheLengthItsWordsStandFor() {
        #expect(countdown(2 * 3600 + 13 * 60 + 1).length == 2 * 3600 + 14 * 60)
        #expect(countdown(61).length == 61)
    }

    @Test func fromTenHoursTheClosedNotchHasRoomForHoursOnly() {
        #expect(countdown(10 * 3600 + 51 * 60).wholeHoursForPill == 11)
        #expect(countdown(10 * 3600).wholeHoursForPill == 10)
        #expect(countdown(10 * 3600 - 60).wholeHoursForPill == nil)
        #expect(countdown(59).wholeHoursForPill == nil)
    }

    @Test func stopsAtThePrayer() {
        #expect(PrayerCountdown.nextChange(after: target, until: target) == nil)
    }

    @Test(arguments: [(3600.0, false), (601, false), (600.5, false), (600, true), (581, true), (1, true), (0, true)])
    func lastTenMinutesAreNear(left: TimeInterval, isNear: Bool) {
        #expect(countdown(left).isNear == isNear)
    }
}

struct PrayerChoicesTests {
    @Test func thePillShowsForTheLastHalfHourOrAlways() {
        #expect(!PrayerPillSetting.last30.shows(secondsLeft: 1801))
        #expect(PrayerPillSetting.last30.shows(secondsLeft: 1800))
        #expect(!PrayerPillSetting.last30.shows(secondsLeft: 0))
        #expect(PrayerPillSetting.always.shows(secondsLeft: 40_000))
    }

    @Test func citiesAreGroupedAndSortedByTheirShownName() {
        let cities = ["london", "cairo", "mecca", "alexandria", "amman"].compactMap(PrayerCity.city)
        let groups = PrayerCityGroup.grouped(cities, locale: Locale(identifier: "en_US")) { $0.id }
        #expect(groups.map(\.group) == [.egypt, .arabWorld, .elsewhere])
        #expect(groups.map { $0.cities.map(\.id) } == [["alexandria", "cairo"], ["amman", "mecca"], ["london"]])
    }

    @Test func anotherZoneIsJudgedByTheClockNotTheName() {
        let now = at(cairo, 12, 22, 12)
        #expect(!cairo.keepsAnotherTime(than: TimeZone(identifier: "Europe/Athens") ?? .gmt, at: now))
        #expect(cairo.keepsAnotherTime(than: .gmt, at: now))
    }
}

struct PrayerStatusPreviousAndShareTests {
    private func status(_ now: Date, _ city: PrayerCity = cairo) -> PrayerStatus {
        PrayerStatus(calculator: calculator(city), city: city, at: now)
    }

    /// Yesterday's Isha, the five prayers of the day and tomorrow's Fajr, in order, from the calculator.
    private func sequence(_ month: Int, _ day: Int) -> [PrayerMoment] {
        let calc = calculator()
        let yesterday = calc.day(containing: at(cairo, month, day - 1, 12)) ?? []
        let today = calc.day(containing: at(cairo, month, day, 12)) ?? []
        let tomorrow = calc.day(containing: at(cairo, month, day + 1, 12)) ?? []
        return (yesterday.filter { $0.prayer == .isha } + today.filter { $0.prayer.isPrayer }
            + tomorrow.filter { $0.prayer == .fajr })
    }

    private func close(_ value: Double?, to expected: Double) -> Bool {
        guard let value else { return false }
        return abs(value - expected) <= 1e-6
    }

    @Test(arguments: [(12, 22), (4, 24), (10, 29)])
    func betweenEachPairOfPrayersThePreviousAndNextAreThoseTwo(month: Int, day: Int) {
        let moments = sequence(month, day)
        for index in 0..<(moments.count - 1) {
            let before = moments[index]
            let after = moments[index + 1]
            let middle = before.date.addingTimeInterval(after.date.timeIntervalSince(before.date) / 2)
            // Exactly at the earlier prayer, mid-way, and one second before the later one.
            for now in [before.date, middle, after.date.addingTimeInterval(-1)] {
                let result = status(now)
                #expect(result.previous == before, "\(before.prayer) to \(after.prayer) at \(now)")
                #expect(result.next == after, "\(before.prayer) to \(after.prayer) at \(now)")
            }
        }
    }

    @Test(arguments: [(12, 22), (4, 24), (10, 29)])
    func shareGoesFromOneToZeroAcrossEachPair(month: Int, day: Int) {
        let moments = sequence(month, day)
        for index in 0..<(moments.count - 1) {
            let before = moments[index]
            let after = moments[index + 1]
            let span = after.date.timeIntervalSince(before.date)
            let middle = before.date.addingTimeInterval(span / 2)
            #expect(close(status(before.date).share(at: before.date), to: 1), "\(before.prayer) to \(after.prayer)")
            #expect(close(status(middle).share(at: middle), to: 0.5), "\(before.prayer) to \(after.prayer)")
            let lastSecond = after.date.addingTimeInterval(-1)
            #expect(
                close(status(lastSecond).share(at: lastSecond), to: 1 / span),
                "\(before.prayer) to \(after.prayer)")
        }
    }

    @Test(arguments: [(4, 24), (10, 29)])
    func overAClockChangeEveryMinuteHasItsPairAndAShareInZeroToOne(month: Int, day: Int) {
        let moments = sequence(month, day)
        guard let first = moments.first, let last = moments.last else {
            Issue.record("no times")
            return
        }
        var now = first.date
        while now < last.date {
            let result = status(now)
            #expect(result.previous == moments.last { $0.date <= now }, "previous at \(now)")
            #expect(result.next == moments.first { $0.date > now }, "next at \(now)")
            let share = result.share(at: now)
            #expect(share.map { (0...1).contains($0) } == true, "share at \(now)")
            now.addTimeInterval(300)
        }
    }

    @Test func beforeFajrThePreviousIsYesterdaysIsha() throws {
        let yesterday = try #require(calculator().day(containing: at(cairo, 12, 21, 12)))
        let isha = try #require(yesterday.last)
        #expect(isha.prayer == .isha)
        #expect(status(time(.fajr, 12, 22) - 60).previous == isha)
        #expect(status(at(cairo, 12, 22, 2)).previous == isha)
    }

    @Test func afterIshaThePreviousIsIshaAndTheNextIsTomorrowsFajr() {
        let isha = PrayerMoment(prayer: .isha, date: time(.isha, 12, 22))
        let fajr = PrayerMoment(prayer: .fajr, date: time(.fajr, 12, 23))
        let result = status(isha.date + 60)
        #expect(result.previous == isha)
        #expect(result.next == fajr)
    }

    @Test func sunriseIsNeverPrevious() {
        #expect(status(time(.sunrise, 12, 22) + 1).previous == PrayerMoment(prayer: .fajr, date: time(.fajr, 12, 22)))
    }

    @Test func shareIsClampedWhenNowIsOutsideThePair() {
        let asr = PrayerMoment(prayer: .asr, date: time(.asr, 12, 22))
        let maghrib = PrayerMoment(prayer: .maghrib, date: time(.maghrib, 12, 22))
        let result = status(asr.date + 60)
        #expect(result.previous == asr && result.next == maghrib)
        #expect(result.share(at: asr.date - 3600) == 1)
        #expect(result.share(at: maghrib.date + 3600) == 0)
    }

    @Test func aDayWithoutTimesHasNoPreviousAndNoShare() {
        let now = at(svalbard, 12, 22, 12)
        let result = status(now, svalbard)
        #expect(result.previous == nil)
        #expect(result.share(at: now) == nil)
    }
}
