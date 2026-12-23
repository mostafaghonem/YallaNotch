import Foundation
import Testing

@testable import NotchCore

/// A Gregorian calendar in `zone`, the way the app builds its calendars.
func taskZoned(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
    return calendar
}

let taskUTC = taskZoned("UTC")
let taskCairo = taskZoned("Africa/Cairo")
let taskLondon = taskZoned("Europe/London")
let taskIslamic: Calendar = {
    var calendar = Calendar(identifier: .islamicUmmAlQura)
    calendar.timeZone = TimeZone(identifier: "Africa/Cairo") ?? .gmt
    return calendar
}()

/// A moment in the zone of `calendar`. Built with Gregorian, so an Islamic calendar gives the same moments.
func taskMoment(
    _ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0
) -> Date {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = calendar.timeZone
    let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    return gregorian.date(from: parts) ?? .distantPast
}

/// 22 December 2026 in Cairo, unless another day is given.
func cairoAt(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    taskMoment(taskCairo, 2026, 12, day, hour, minute)
}

func taskDay(_ year: Int, _ month: Int, _ day: Int) -> TaskDay {
    TaskDay(year: year, month: month, day: day)
}

func taskClock(_ hour: Int, _ minute: Int) -> ClockTime {
    ClockTime(hour: hour, minute: minute)!
}

/// A task on a day of December 2026 unless another month or year is given; from and to are (hour, minute).
func makeTask(
    _ title: String, day: Int, from: (Int, Int), to: (Int, Int), done: Bool = false,
    month: Int = 12, year: Int = 2026
) -> TaskItem {
    TaskItem(
        title: title, day: taskDay(year, month, day),
        from: taskClock(from.0, from.1), to: taskClock(to.0, to.1), isDone: done)
}

/// Titles of a list of tasks, in order, for readable expectations.
func titles(_ items: [TaskItem]) -> [String] {
    items.map(\.title)
}

/// Everything the plan answers at `moment`, as text, so that a difference shows in the failure.
func taskAnswers(_ plan: TaskPlan, at moment: Date, _ calendar: Calendar) -> [String] {
    var lines = [
        "today " + titles(plan.today(at: moment, calendar: calendar)).joined(separator: ","),
        "earlier " + titles(plan.earlier(at: moment, calendar: calendar)).joined(separator: ","),
        "home " + (plan.forHome(at: moment, calendar: calendar)?.title ?? "-"),
    ]
    let groups = plan.later(at: moment, calendar: calendar).map { group in
        "\(group.day.month)/\(group.day.day) " + titles(group.tasks).joined(separator: ",")
    }
    lines.append("later " + groups.joined(separator: " | "))
    let window = plan.homeList(at: moment, calendar: calendar, limit: 2)
    lines.append("window " + titles(window.tasks).joined(separator: ",")
        + " hidden \(window.hidden) done \(window.done) of \(window.total)")
    lines += plan.items.map { "\($0.title) \(plan.state(of: $0, at: moment, calendar: calendar))" }
    return lines
}

/// Nothing the plan answers changes between `moment` and its next change: checked at both ends.
func expectTaskSteady(
    _ plan: TaskPlan, from moment: Date, _ calendar: Calendar,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    guard let change = plan.nextChange(after: moment, calendar: calendar) else {
        Issue.record("no next change after \(moment)", sourceLocation: sourceLocation)
        return
    }
    #expect(change > moment, sourceLocation: sourceLocation)
    #expect(
        taskAnswers(plan, at: change.addingTimeInterval(-1), calendar)
            == taskAnswers(plan, at: moment, calendar),
        sourceLocation: sourceLocation)
}
