import Foundation

public struct MCPDay: Encodable, Sendable {
    struct Moment: Encodable, Sendable {
        let name, at: String
    }

    struct ScheduledTask: Encodable, Sendable {
        let id: UUID
        let title, start, end: String
        let done: Bool
    }

    struct BusyInterval: Encodable, Sendable {
        let start, end: String
    }

    struct Focus: Encodable, Sendable {
        let remainingSeconds: Int
        let paused: Bool
    }

    let date, timeZone, prayerCity, prayerTimeZone: String
    let prayers: [Moment]?
    let tasks: [ScheduledTask]
    let busy: [BusyInterval]?
    let focus: Focus?

    private enum CodingKeys: String, CodingKey {
        case date, timeZone, prayerCity, prayerTimeZone, prayers, tasks, busy, focus
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(date, forKey: .date)
        try values.encode(timeZone, forKey: .timeZone)
        try values.encode(prayerCity, forKey: .prayerCity)
        try values.encode(prayerTimeZone, forKey: .prayerTimeZone)
        try values.encode(prayers, forKey: .prayers)
        try values.encode(tasks, forKey: .tasks)
        try values.encode(busy, forKey: .busy)
        try values.encode(focus, forKey: .focus)
    }

    public static func window(_ day: TaskDay, in calendar: Calendar) throws -> DateInterval {
        guard let start = day.start(in: calendar),
              let interval = gregorian(in: calendar).dateInterval(of: .day, for: start)
        else { throw MCPFailure.invalidInput }
        return interval
    }

    public static func busy(_ events: [CalendarEvent], permitted: Bool, window: DateInterval) -> [DateInterval]? {
        guard permitted else { return nil }
        var intervals: [DateInterval] = []
        for event in events.sorted(by: { $0.start < $1.start }) where !event.isDeclined {
            let start = max(window.start, event.start)
            let end = min(window.end, event.end)
            guard start < end else { continue }
            if let last = intervals.last, start < last.end {
                intervals[intervals.count - 1] = DateInterval(start: last.start, end: max(last.end, end))
            } else {
                intervals.append(DateInterval(start: start, end: end))
            }
        }
        return intervals
    }

    public static func read(
        day: TaskDay, now: Date, calendar: Calendar, city: PrayerCity, method: PrayerMethod,
        asr: AsrRule, plan: TaskPlan, busy: [DateInterval]?, timer: TimerEngine
    ) throws -> MCPDay {
        let window = try window(day, in: calendar)
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = calendar.timeZone
        let calculator = PrayerCalculator(city: city, method: method, asr: asr)
        let prayers = prayerMoments(in: window, city: city, calculator: calculator)?.map {
            Moment(name: $0.prayer.rawValue, at: formatter.string(from: $0.date))
        }
        let tasks = plan.items.compactMap { item -> ScheduledTask? in
            guard let interval = item.interval(in: calendar), interval.duration > 0,
                  interval.start < window.end, interval.end > window.start
            else { return nil }
            return ScheduledTask(id: item.id, title: item.title, start: formatter.string(from: interval.start),
                                 end: formatter.string(from: interval.end), done: item.isDone)
        }
        return MCPDay(
            date: String(format: "%04d-%02d-%02d", day.year, day.month, day.day),
            timeZone: calendar.timeZone.identifier, prayerCity: city.id, prayerTimeZone: city.timeZoneID,
            prayers: prayers, tasks: tasks,
            busy: busy?.map { BusyInterval(start: formatter.string(from: $0.start), end: formatter.string(from: $0.end)) },
            focus: day == TaskDay(now, calendar: calendar) ? focus(timer, now: now) : nil
        )
    }

    private static func prayerMoments(
        in window: DateInterval, city: PrayerCity, calculator: PrayerCalculator
    ) -> [PrayerMoment]? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        var day = TaskDay(window.start, calendar: calendar).adding(days: -1)
        let last = TaskDay(window.end.addingTimeInterval(-1), calendar: calendar).adding(days: 1)
        var moments: [PrayerMoment] = []
        while day <= last {
            if let start = day.start(in: calendar), let schedule = calculator.day(containing: start) {
                for moment in schedule where moment.date >= window.start && moment.date < window.end {
                    if !moments.contains(moment) { moments.append(moment) }
                }
            }
            day = day.adding(days: 1)
        }
        return moments.isEmpty ? nil : moments.sorted { $0.date < $1.date }
    }

    private static func focus(_ timer: TimerEngine, now: Date) -> Focus? {
        guard timer.session == .focus else { return nil }
        switch timer.status {
        case .running(let end) where end > now:
            return Focus(remainingSeconds: timer.wholeSeconds(now: now), paused: false)
        case .paused:
            return Focus(remainingSeconds: timer.wholeSeconds(now: now), paused: true)
        default:
            return nil
        }
    }
}
