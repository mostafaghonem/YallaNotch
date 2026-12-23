import Foundation
import Testing

@testable import NotchCore

struct TaskDayTests {
    @Test(arguments: [
        ((2026, 1, 31), (2026, 2, 1)),
        ((2026, 2, 28), (2026, 3, 1)),
        ((2028, 2, 28), (2028, 2, 29)),
        ((2028, 2, 29), (2028, 3, 1)),
        ((2026, 12, 31), (2027, 1, 1)),
    ])
    func addingOneDayFollowsTheGregorianCalendar(from: (Int, Int, Int), to: (Int, Int, Int)) {
        let day = taskDay(from.0, from.1, from.2)
        #expect(day.adding(days: 1) == taskDay(to.0, to.1, to.2))
        #expect(day.adding(days: 1).adding(days: -1) == day)
    }

    @Test func addingManyDaysCrossesMonthsAndYearsAndZeroChangesNothing() {
        #expect(taskDay(2026, 12, 22).adding(days: 40) == taskDay(2027, 1, 31))
        #expect(taskDay(2027, 1, 1).adding(days: -1) == taskDay(2026, 12, 31))
        #expect(taskDay(2026, 1, 1).adding(days: 365) == taskDay(2027, 1, 1))
        #expect(taskDay(2026, 12, 22).adding(days: 0) == taskDay(2026, 12, 22))
    }

    @Test func startIsMidnightInTheZoneOfTheCalendar() throws {
        let day = taskDay(2026, 12, 22)
        let start = try #require(day.start(in: taskCairo))
        #expect(start == taskMoment(taskCairo, 2026, 12, 22))
        #expect(day.start(in: taskLondon) != start)
    }

    /// The clocks move at midnight on 24 April 2026 in Cairo, so the day starts at 01:00 and has 23 hours.
    @Test func aDayWithTheClocksMovingForwardStartsWhereItsFirstMomentIs() throws {
        let day = taskDay(2026, 4, 24)
        let start = try #require(day.start(in: taskCairo))
        let interval = try #require(taskCairo.dateInterval(of: .day, for: taskMoment(taskCairo, 2026, 4, 24, 12)))
        #expect(start == interval.start)
        #expect(interval.duration == 23 * 3600)
        #expect(day.adding(days: 1).start(in: taskCairo) == interval.end)
    }

    /// The clocks move back at midnight on 29 October 2026 in Cairo, so the day has 25 hours.
    @Test func aDayWithTheClocksMovingBackStartsAtMidnightAndHasTwentyFiveHours() throws {
        let day = taskDay(2026, 10, 29)
        let start = try #require(day.start(in: taskCairo))
        let interval = try #require(taskCairo.dateInterval(of: .day, for: taskMoment(taskCairo, 2026, 10, 29, 12)))
        #expect(start == interval.start)
        #expect(interval.duration == 25 * 3600)
        #expect(day.adding(days: 1).start(in: taskCairo) == interval.end)
    }

    @Test(arguments: [(2027, 2, 29), (2026, 4, 31), (2026, 13, 1)])
    func aDayThatDoesNotExistHasNoStart(year: Int, month: Int, day: Int) {
        #expect(taskDay(year, month, day).start(in: taskCairo) == nil)
    }

    @Test func theIslamicCalendarInCairoGivesTheSameDays() {
        let day = taskDay(2026, 12, 22)
        #expect(day.start(in: taskIslamic) == day.start(in: taskCairo))
        #expect(day.adding(days: 1).start(in: taskIslamic) == day.adding(days: 1).start(in: taskCairo))
    }
}
