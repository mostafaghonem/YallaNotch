import Foundation
import Testing

@testable import NotchCore

struct MCPDayTests {
    @Test func revokedSinceLoad() throws {
        let w = try MCPDay.window(taskDay(2026,12,22), in: taskUTC)
        let e = CalendarEvent(id: "private-id", title: "private-name", start: w.start, end: w.end,
            isAllDay: true, isDeclined: false, colour: .init(red: 0, green: 0, blue: 0))
        #expect(MCPDay.busy([e], permitted: false, window: w) == nil)
        #expect(MCPDay.busy([e], permitted: true, window: w) == [w])
        #expect(MCPDay.busy([], permitted: true, window: w) == [])
    }
    @Test func realDayLengths() throws {
        #expect(try MCPDay.window(taskDay(2026,3,29), in: taskLondon).duration == 23 * 3600)
        #expect(try MCPDay.window(taskDay(2026,10,25), in: taskLondon).duration == 25 * 3600)
    }
    @Test func cairoPrayersOnTheMacsDay() throws {
        let mac = taskZoned("America/Los_Angeles")
        let w = try MCPDay.window(taskDay(2026,12,22), in: mac)
        let result = try MCPDay.read(day: taskDay(2026,12,22), now: w.start, calendar: mac,
            city: .cairo, method: .egyptian, asr: .standard, plan: .init(items: []), busy: nil, timer: .init())
        let moments = try #require(result.prayers)
        #expect(moments.map(\.name) == ["dhuhr","asr","maghrib","isha","fajr","sunrise"])
        #expect(moments.allSatisfy { $0.at.hasPrefix("2026-12-22T") && $0.at.hasSuffix("-08:00") })
    }

    @Test func calendarPayloadHasOnlyTimes() throws {
        let day = taskDay(2026, 12, 22)
        let window = try MCPDay.window(day, in: taskUTC)
        let event = CalendarEvent(id: "private-id", title: "private-name", start: window.start, end: window.end,
            isAllDay: true, isDeclined: false, colour: .init(red: 0, green: 0, blue: 0))
        let busy = MCPDay.busy([event], permitted: true, window: window)
        let result = try MCPDay.read(day: day, now: window.start, calendar: taskUTC,
            city: .cairo, method: .egyptian, asr: .standard, plan: .init(items: []), busy: busy, timer: .init())
        let data = try JSONEncoder().encode(result)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("private-id"))
        #expect(!text.contains("private-name"))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let intervals = try #require(json["busy"] as? [[String: String]])
        #expect(intervals.count == 1)
        #expect(intervals.first?.keys.sorted() == ["end", "start"])
    }

    @Test func busyClipsAndMergesOnlyAcceptedSpans() throws {
        let window = try MCPDay.window(taskDay(2026, 12, 22), in: taskUTC)
        func event(_ start: Double, _ end: Double, declined: Bool = false) -> CalendarEvent {
            CalendarEvent(id: UUID().uuidString, title: "", start: window.start.addingTimeInterval(start),
                end: window.start.addingTimeInterval(end), isAllDay: false, isDeclined: declined,
                colour: .init(red: 0, green: 0, blue: 0))
        }
        let events = [event(10, 30), event(-10, 20), event(25, 90, declined: true), event(50, 50),
                      event(60, 90000), event(86400, 90000)]
        let expected = [
            DateInterval(start: window.start, duration: 30),
            DateInterval(start: window.start.addingTimeInterval(60), end: window.end)
        ]
        #expect(MCPDay.busy(events, permitted: true, window: window) == expected)
    }

    @Test func overnightTasksAndFocusRespectTheRequestedDay() throws {
        let day = taskDay(2026, 12, 22)
        let now = try MCPDay.window(day, in: taskUTC).start
        let task = TaskItem(title: "Late", day: day, from: taskClock(23, 0), to: taskClock(1, 0))
        var timer = TimerEngine()
        timer.select(.pomodoro(.init()))
        timer.start(now: now)
        timer.pause(now: now.addingTimeInterval(30))
        func read(_ requested: TaskDay) throws -> MCPDay {
            try MCPDay.read(day: requested, now: now, calendar: taskUTC, city: .cairo,
                method: .egyptian, asr: .standard, plan: .init(items: [task]), busy: nil, timer: timer)
        }
        let today = try read(day)
        #expect(today.focus?.paused == true)
        #expect(today.focus?.remainingSeconds == 1470)
        #expect(today.tasks.first?.end.hasPrefix("2026-12-23T01:00") == true)
        let tomorrow = try read(day.adding(days: 1))
        #expect(tomorrow.tasks.map(\.id) == [task.id])
        let data = try JSONEncoder().encode(tomorrow)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["focus"] is NSNull)
        #expect(json["busy"] is NSNull)
    }
}
