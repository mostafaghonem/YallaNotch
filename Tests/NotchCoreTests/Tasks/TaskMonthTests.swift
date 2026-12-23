import Foundation
import Testing
@testable import NotchCore

struct TaskMonthTests {
    private func day(_ year: Int, _ month: Int, _ day: Int) -> TaskDay {
        TaskDay(year: year, month: month, day: day)
    }

    @Test func monthOfADayAndItsNeighbours() {
        let december = TaskMonth(containing: day(2026, 12, 22))
        #expect(december == TaskMonth(year: 2026, month: 12))
        #expect(december.adding(months: 1) == TaskMonth(year: 2027, month: 1))
        #expect(december.adding(months: -12) == TaskMonth(year: 2025, month: 12))
        #expect(december.adding(months: -1) < december)
        #expect(december.first == day(2026, 12, 1))
    }

    /// Always six rows of seven, so that nothing moves from one month to the next.
    @Test func weeksStartOnTheAskedWeekday() {
        // 1 December 2026 is a Tuesday. Weekdays count from Sunday, 1.
        let december = TaskMonth(year: 2026, month: 12)
        let sunday = december.weeks(firstWeekday: 1)
        #expect(sunday.count == 6)
        #expect(sunday.allSatisfy { $0.count == 7 })
        #expect(sunday[0] == [nil, nil, day(2026, 12, 1), day(2026, 12, 2), day(2026, 12, 3), day(2026, 12, 4), day(2026, 12, 5)])
        #expect(sunday.joined().compactMap(\.self).count == 31)
        #expect(sunday[5].allSatisfy { $0 == nil })

        let saturday = december.weeks(firstWeekday: 7)
        #expect(saturday[0][3] == day(2026, 12, 1))
    }

    @Test func aMonthThatNeedsSixWeeks() {
        // 1 January 2027 is a Friday: six rows from Saturday, six from Sunday too.
        let january = TaskMonth(year: 2027, month: 1)
        for first in [1, 7] {
            #expect(january.weeks(firstWeekday: first)[5].contains { $0 != nil })
        }
        #expect(january.weeks(firstWeekday: 1)[5][0] == day(2027, 1, 31))
    }

    @Test func februaryOfALeapYear() {
        #expect(TaskMonth(year: 2028, month: 2).weeks(firstWeekday: 1).joined().compactMap(\.self).count == 29)
    }

    @Test func pastDaysCannotBeChosenExceptTheTasksOwn() {
        let today = day(2026, 12, 22)
        #expect(TaskMonth.canChoose(today, today: today, own: nil))
        #expect(TaskMonth.canChoose(day(2027, 3, 1), today: today, own: nil))
        #expect(!TaskMonth.canChoose(day(2026, 12, 21), today: today, own: nil))
        #expect(TaskMonth.canChoose(day(2026, 12, 19), today: today, own: day(2026, 12, 19)))
        #expect(!TaskMonth.canChoose(day(2026, 12, 20), today: today, own: day(2026, 12, 19)))
    }
}
