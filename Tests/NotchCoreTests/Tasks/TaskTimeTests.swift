import Foundation
import Testing

@testable import NotchCore

struct TaskTimeTests {
    @Test func clockTimeAcceptsTheEdgesOfTheDay() {
        #expect(ClockTime(hour: 0, minute: 0) != nil)
        #expect(ClockTime(hour: 23, minute: 59) != nil)
    }

    @Test func clockTimeRejectsValuesOutsideTheDay() {
        #expect(ClockTime(hour: 24, minute: 0) == nil)
        #expect(ClockTime(hour: 12, minute: 60) == nil)
        #expect(ClockTime(hour: -1, minute: 0) == nil)
        #expect(ClockTime(hour: 0, minute: -1) == nil)
    }

    @Test func clockTimesCompareByHourThenMinute() {
        #expect(taskClock(9, 59) < taskClock(10, 0))
        #expect(taskClock(10, 0) < taskClock(10, 1))
        #expect(!(taskClock(10, 1) < taskClock(10, 1)))
    }

    @Test func decodingAcceptsAValidClockTime() throws {
        let json = Data(#"{"hour":7,"minute":5}"#.utf8)
        #expect(try JSONDecoder().decode(ClockTime.self, from: json) == taskClock(7, 5))
    }

    @Test func decodingRejectsAClockTimeOutsideTheDay() {
        let json = Data(#"{"hour":24,"minute":0}"#.utf8)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ClockTime.self, from: json)
        }
    }

    @Test func taskDayIsReadInTheZoneOfTheCalendar() {
        // 23:30 on 22 December in UTC is 01:30 on 23 December in Cairo (UTC+2 in winter).
        let moment = taskMoment(taskUTC, 2026, 12, 22, 23, 30)
        #expect(TaskDay(moment, calendar: taskUTC) == taskDay(2026, 12, 22))
        #expect(TaskDay(moment, calendar: taskCairo) == taskDay(2026, 12, 23))
    }

    @Test func islamicCalendarGivesTheSameDayAsGregorian() {
        let moment = cairoAt(22, 10)
        #expect(TaskDay(moment, calendar: taskIslamic) == TaskDay(moment, calendar: taskCairo))
        #expect(TaskDay(moment, calendar: taskIslamic) == taskDay(2026, 12, 22))
    }

    @Test func daysCompareByDate() {
        #expect(taskDay(2026, 12, 31) < taskDay(2027, 1, 1))
        #expect(taskDay(2026, 12, 22) < taskDay(2026, 12, 23))
        #expect(!(taskDay(2026, 12, 23) < taskDay(2026, 12, 23)))
    }
}
