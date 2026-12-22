import Foundation

/// How an event lies across one day, which decides what its time says.
public enum EventSpan: Equatable, Sendable {
    /// An all-day event, or one that covers the whole day.
    case allDay
    /// Starts and ends on the day.
    case range
    /// Starts on the day and goes on past it.
    case from
    /// Started before the day.
    case until
}

public struct AgendaItem: Identifiable, Equatable, Sendable {
    public let event: CalendarEvent
    public let span: EventSpan
    public var id: String { event.id }
}

public struct AgendaDay: Equatable, Sendable {
    public let start: Date
    /// What is still to show: all-day events first, then by start.
    public let items: [AgendaItem]
    /// True also when every one of them is over.
    public let hadEvents: Bool

    /// A day by its date and not its moment, so that a selection outlives a change of time zone.
    public static func selection(of date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.era, .year, .month, .day], from: date)
    }
}

/// The next seven days as they stand at one moment.
public struct Agenda: Equatable, Sendable {
    /// How far ahead Home looks.
    public static let homeLead: TimeInterval = 12 * 60 * 60

    /// Today and the six days after it. Never empty.
    public let days: [AgendaDay]
    /// The event under way that started last.
    public let currentID: String?
    /// The first event still to start.
    public let nextID: String?
    /// Events with a time of day that are not over, by start.
    private let timed: [CalendarEvent]
    private let tomorrow: Date

    init(days: [AgendaDay], timed: [CalendarEvent], now: Date, tomorrow: Date) {
        self.days = days
        self.timed = timed
        self.tomorrow = tomorrow
        currentID = Self.current(in: timed, at: now)?.id
        nextID = Self.next(in: timed, at: now)?.id
    }

    /// The day chosen, or today when nothing is chosen or the choice has passed.
    public func day(selected: DateComponents?, calendar: Calendar) -> AgendaDay {
        days.first { AgendaDay.selection(of: $0.start, calendar: calendar) == selected } ?? days[0]
    }

    /// The row the day's list should open at.
    public func focus(in day: AgendaDay) -> String? {
        [currentID, nextID].compactMap(\.self).first { id in day.items.contains { $0.id == id } }
    }

    /// The event under way, or else the one that starts within `homeLead`.
    public func homeEvent(at now: Date) -> CalendarEvent? {
        if let current = Self.current(in: timed, at: now) { return current }
        guard let next = Self.next(in: timed, at: now), next.start.timeIntervalSince(now) <= Self.homeLead
        else { return nil }
        return next
    }

    /// When the agenda or Home's event next differs: a start, an end, an event coming within reach
    /// of Home, or midnight.
    public func nextChange(after now: Date) -> Date? {
        let moments = timed.flatMap { [$0.start, $0.end, $0.start.addingTimeInterval(-Self.homeLead)] }
        return (moments + [tomorrow]).filter { $0 > now }.min()
    }

    /// Whole minutes left, rounded up.
    public static func minutes(until start: Date, from now: Date) -> Int {
        max(0, Int((start.timeIntervalSince(now) / 60).rounded(.up)))
    }

    private static func current(in timed: [CalendarEvent], at now: Date) -> CalendarEvent? {
        let underWay = timed.filter { $0.start <= now && $0.end > now }
        guard let latest = underWay.map(\.start).max() else { return nil }
        return underWay.first { $0.start == latest }
    }

    private static func next(in timed: [CalendarEvent], at now: Date) -> CalendarEvent? {
        timed.first { $0.start > now }
    }
}

public enum AgendaBuilder {
    private static let dayCount = 7

    /// The time the events have to be fetched for.
    public static func window(now: Date, calendar: Calendar) -> DateInterval {
        let starts = dayStarts(now: now, calendar: calendar)
        return DateInterval(start: starts[0], end: starts[dayCount])
    }

    public static func build(events: [CalendarEvent], now: Date, calendar: Calendar) -> Agenda {
        let shown = events.filter { !$0.isDeclined }.sorted(by: precedes)
        let starts = dayStarts(now: now, calendar: calendar)
        let days = zip(starts, starts.dropFirst()).map { start, end in
            let onDay = shown.filter { $0.start < end && ($0.end > start || $0.start >= start) }
            let items = onDay
                .filter { $0.isAllDay || $0.end > now }
                .map { AgendaItem(event: $0, span: span(of: $0, from: start, to: end)) }
            return AgendaDay(start: start, items: items, hadEvents: !onDay.isEmpty)
        }
        let timed = shown.filter { !$0.isAllDay && $0.end > now }
        return Agenda(days: days, timed: timed, now: now, tomorrow: starts[1])
    }

    /// The first moment of today, of each day shown and of the day after them. Stepped from noon:
    /// where the clocks jump over midnight, a day that starts at 01:00 must not move the others.
    private static func dayStarts(now: Date, calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today) ?? today
        return (0...dayCount).map { offset in
            calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: noon) ?? noon)
        }
    }

    private static func span(of event: CalendarEvent, from start: Date, to end: Date) -> EventSpan {
        let isEarlier = event.start < start
        if event.isAllDay || (event.start <= start && event.end >= end) { return .allDay }
        if isEarlier { return .until }
        return event.end > end ? .from : .range
    }

    private static func precedes(_ left: CalendarEvent, _ right: CalendarEvent) -> Bool {
        if left.isAllDay != right.isAllDay { return left.isAllDay }
        return (left.start, left.end, left.title, left.id) < (right.start, right.end, right.title, right.id)
    }
}
