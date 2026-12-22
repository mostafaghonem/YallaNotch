import Foundation
import Testing

@testable import NotchCore

private func gregorian(_ zone: String = "UTC") -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
    return calendar
}

private let utc = gregorian()

/// 22 December 2026 unless another day is given.
private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, second: Int = 0) -> Date {
    let parts = DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second)
    return utc.date(from: parts) ?? .distantPast
}

private func event(
    _ id: String, _ start: Date, _ end: Date, allDay: Bool = false, declined: Bool = false
) -> CalendarEvent {
    CalendarEvent(
        id: id, title: id, start: start, end: end, isAllDay: allDay, isDeclined: declined,
        colour: CalendarColour(red: 0, green: 0.5, blue: 1))
}

private let now = date(22, 10, 42)

private func build(_ events: [CalendarEvent], at moment: Date = now) -> Agenda {
    AgendaBuilder.build(events: events, now: moment, calendar: utc)
}

private func ids(_ day: AgendaDay) -> [String] { day.items.map(\.id) }

struct AgendaBuilderTests {
    @Test func hasSevenDaysFromToday() {
        let agenda = build([])
        #expect(agenda.days.map(\.start) == (22...28).map { date($0) })
        #expect(AgendaBuilder.window(now: now, calendar: utc) == DateInterval(start: date(22), end: date(29)))
    }

    @Test func emptyDayHasNoEvents() {
        let day = build([]).days[0]
        #expect(day.items.isEmpty)
        #expect(!day.hadEvents)
    }

    @Test func endedEventsAreHiddenButRemembered() {
        let day = build([event("done", date(22, 9), date(22, 10, 42))]).days[0]
        #expect(day.items.isEmpty)
        #expect(day.hadEvents)
    }

    @Test func declinedEventsAreAsIfAbsent() {
        let agenda = build([event("no", date(22, 10), date(22, 12), declined: true)])
        #expect(agenda.days[0].items.isEmpty)
        #expect(!agenda.days[0].hadEvents)
        #expect(agenda.currentID == nil)
    }

    @Test func allDayEventsComeFirstThenByStart() {
        let agenda = build([
            event("late", date(22, 15), date(22, 16)),
            event("early", date(22, 11), date(22, 12)),
            event("day b", date(22), date(22, 23, 59, second: 59), allDay: true),
            event("day a", date(22), date(22, 23, 59, second: 59), allDay: true),
        ])
        #expect(ids(agenda.days[0]) == ["day a", "day b", "early", "late"])
        #expect(agenda.days[0].items[0].span == .allDay)
        #expect(agenda.days[1].items.isEmpty)
    }

    @Test func eventEndingAtMidnightStaysOnItsDay() {
        let agenda = build([event("late", date(22, 22), date(23))])
        #expect(agenda.days[0].items.map(\.span) == [.range])
        #expect(agenda.days[1].items.isEmpty)
    }

    @Test func eventStartingAtMidnightBelongsToTheNewDay() {
        let agenda = build([event("early", date(23), date(23, 1))])
        #expect(agenda.days[0].items.isEmpty)
        #expect(ids(agenda.days[1]) == ["early"])
    }

    @Test func zeroLengthEventAtMidnightIsOnThatDay() {
        let agenda = build([event("mark", date(23), date(23))])
        #expect(agenda.days[0].items.isEmpty)
        #expect(ids(agenda.days[1]) == ["mark"])
    }

    @Test func spanningEventAppearsOnEachDayAndSaysHow() {
        let agenda = build([event("trip", date(22, 18), date(25, 14))])
        #expect(agenda.days.map { $0.items.first?.span } == [.from, .allDay, .allDay, .until, nil, nil, nil])
    }

    @Test func spanningEventFromYesterdayIsOnToday() {
        let agenda = build([event("night", date(21, 23), date(22, 14))])
        #expect(agenda.days[0].items.map(\.span) == [.until])
        #expect(agenda.currentID == "night")
    }

    @Test func allDayEventOverSeveralDaysIsOnEach() {
        let agenda = build([event("fair", date(21), date(23, 23, 59, second: 59), allDay: true)])
        #expect(agenda.days.map { !$0.items.isEmpty } == [true, true, false, false, false, false, false])
    }

    @Test func currentIsTheOneThatStartedLast() {
        let agenda = build([
            event("long", date(22, 9), date(22, 17)),
            event("short", date(22, 10, 30), date(22, 11)),
            event("soon", date(22, 11), date(22, 12)),
            event("holiday", date(22), date(22, 23, 59, second: 59), allDay: true),
        ])
        #expect(agenda.currentID == "short")
        #expect(agenda.nextID == "soon")
    }

    @Test func startingNowIsCurrent() {
        #expect(build([event("on", now, date(22, 11))]).currentID == "on")
    }

    @Test func nextMayBeOnALaterDay() {
        let agenda = build([event("tomorrow", date(23, 9), date(23, 10))])
        #expect(agenda.currentID == nil)
        #expect(agenda.nextID == "tomorrow")
    }

    @Test func daylightSavingDaysStartWhereTheCalendarSays() throws {
        // Egypt springs forward at midnight, so that day has no 00:00.
        let cairo = gregorian("Africa/Cairo")
        let january = try #require(cairo.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        let spring = try #require(cairo.timeZone.nextDaylightSavingTimeTransition(after: january))
        let before = try #require(cairo.date(byAdding: .day, value: -2, to: spring))
        let agenda = AgendaBuilder.build(events: [], now: before, calendar: cairo)
        #expect(agenda.days.map(\.start) == agenda.days.map { cairo.startOfDay(for: $0.start) })
        #expect(Set(agenda.days.map { cairo.component(.day, from: $0.start) }).count == 7)
        #expect(agenda.days.map { cairo.component(.hour, from: $0.start) }.contains(1))
        #expect(cairo.component(.hour, from: agenda.days[6].start) == 0)
    }

    @Test func eventOnADaylightSavingDayStaysOnIt() throws {
        let london = gregorian("Europe/London")
        func at(_ day: Int, _ hour: Int) throws -> Date {
            try #require(london.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour)))
        }
        // Clocks go forward on 29 March 2026: the day has 23 hours.
        let agenda = AgendaBuilder.build(
            events: [event("late", try at(29, 23), try at(30, 0))], now: try at(28, 12), calendar: london)
        #expect(agenda.days.map { $0.items.count } == [0, 1, 0, 0, 0, 0, 0])
    }

    @Test(arguments: [(10, 42, "now"), (11, 30, "soon")])
    func homeShowsTheCurrentThenTheNext(hour: Int, minute: Int, expected: String) {
        let agenda = build([
            event("now", date(22, 10), date(22, 11)), event("soon", date(22, 12), date(22, 13)),
        ])
        #expect(agenda.homeEvent(at: date(22, hour, minute))?.id == expected)
    }

    @Test func homeLooksTwelveHoursAhead() {
        let agenda = build([event("far", date(22, 22, 42), date(22, 23))])
        #expect(agenda.homeEvent(at: now)?.id == "far")
        #expect(agenda.homeEvent(at: date(22, 10, 41)) == nil)
    }

    @Test func homeNeverTakesAllDayOrDeclined() {
        let agenda = build([
            event("day", date(22), date(22, 23, 59, second: 59), allDay: true),
            event("no", date(22, 11), date(22, 12), declined: true),
        ])
        #expect(agenda.homeEvent(at: now) == nil)
    }

    @Test func minutesAreRoundedUp() {
        #expect(Agenda.minutes(until: date(22, 11), from: date(22, 10, 42)) == 18)
        #expect(Agenda.minutes(until: date(22, 11), from: date(22, 10, 42, second: 30)) == 18)
        #expect(Agenda.minutes(until: date(22, 11), from: date(22, 10, 59, second: 59)) == 1)
        #expect(Agenda.minutes(until: date(22, 11), from: date(22, 11)) == 0)
    }

    @Test func wakesForStartsEndsTheCardAndMidnight() {
        let agenda = build([
            event("a", date(22, 11), date(22, 12)), event("b", date(23, 9), date(23, 10)),
        ])
        #expect(agenda.nextChange(after: now) == date(22, 11))
        #expect(agenda.nextChange(after: date(22, 11)) == date(22, 12))
        // Twelve hours before "b".
        #expect(agenda.nextChange(after: date(22, 12)) == date(22, 21))
        #expect(agenda.nextChange(after: date(22, 21)) == date(23))
    }

    @Test func aPassedSelectionReturnsToToday() {
        let agenda = build([], at: date(23, 0, 1))
        let yesterday = DateComponents(era: 1, year: 2026, month: 12, day: 22)
        let friday = DateComponents(era: 1, year: 2026, month: 12, day: 25)
        #expect(agenda.day(selected: yesterday, calendar: utc).start == date(23))
        #expect(agenda.day(selected: friday, calendar: utc).start == date(25))
        #expect(agenda.day(selected: nil, calendar: utc).start == date(23))
    }

    @Test func aSelectionSurvivesAChangeOfTimeZone() {
        let tokyo = gregorian("Asia/Tokyo")
        let agenda = AgendaBuilder.build(events: [], now: now, calendar: tokyo)
        let friday = agenda.days[3]
        let selection = AgendaDay.selection(of: friday.start, calendar: tokyo)
        let moved = AgendaBuilder.build(events: [], now: now, calendar: utc)
        #expect(utc.component(.day, from: moved.day(selected: selection, calendar: utc).start) == selection.day)
    }

    @Test func theListOpensAtTheCurrentOrNext() {
        let agenda = build([
            event("day", date(22), date(22, 23, 59, second: 59), allDay: true),
            event("long", date(22, 9), date(22, 17)),
            event("short", date(22, 10, 30), date(22, 11)),
            event("soon", date(22, 11), date(22, 12)),
            event("other", date(23, 9), date(23, 10)),
        ])
        #expect(agenda.focus(in: agenda.days[0]) == "short")
        #expect(agenda.focus(in: agenda.days[1]) == nil)
        let later = build([event("other", date(23, 9), date(23, 10))])
        #expect(later.focus(in: later.days[1]) == "other")
    }
}
