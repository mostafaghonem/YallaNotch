import Foundation
import Testing

@testable import NotchCore

struct TaskItemTests {
    @Test func intervalIsTheWallClockTimeOfTheDay() {
        let item = makeTask("a", day: 22, from: (9, 0), to: (10, 30))
        #expect(
            item.interval(in: taskCairo)
                == DateInterval(start: cairoAt(22, 9), end: cairoAt(22, 10, 30)))
    }

    @Test func equalStartAndEndRunsToTheNextDay() {
        let item = makeTask("a", day: 22, from: (10, 0), to: (10, 0))
        #expect(
            item.interval(in: taskCairo)
                == DateInterval(start: cairoAt(22, 10), end: cairoAt(23, 10)))
    }

    @Test func endBeforeStartCrossesMidnight() {
        let item = makeTask("a", day: 22, from: (23, 0), to: (1, 0))
        #expect(
            item.interval(in: taskCairo)
                == DateInterval(start: cairoAt(22, 23), end: cairoAt(23, 1)))
    }

    @Test func missingTimeOnTheClockChangeMovesForwardWithPositiveLength() throws {
        // Cairo's clocks jump from 00:00 to 01:00 on 30 April 2027.
        let item = makeTask("gap", day: 30, from: (0, 15), to: (0, 45), month: 4, year: 2027)
        let interval = try #require(item.interval(in: taskCairo))
        #expect(interval.duration == 1800)
        #expect(TaskDay(interval.start, calendar: taskCairo) == taskDay(2027, 4, 30))
        #expect(TaskDay(interval.end, calendar: taskCairo) == taskDay(2027, 4, 30))
    }

    @Test func endThatFallsInTheGapIsNeverBeforeTheStart() throws {
        // The start moves to 01:30 and the end is 01:00, so the end is clamped to the start.
        let item = makeTask("gap", day: 30, from: (0, 30), to: (1, 0), month: 4, year: 2027)
        let interval = try #require(item.interval(in: taskCairo))
        #expect(interval.duration == 0)
        #expect(TaskDay(interval.start, calendar: taskCairo) == taskDay(2027, 4, 30))
    }

    @Test func repeatedHourStaysOnItsDay() throws {
        // Cairo's clocks go back at 00:00 on 29 October 2027, so 23:00 to 00:00 happens twice.
        let item = makeTask("late", day: 28, from: (23, 0), to: (23, 30), month: 10, year: 2027)
        let interval = try #require(item.interval(in: taskCairo))
        #expect(interval.duration == 1800)
        #expect(TaskDay(interval.start, calendar: taskCairo) == taskDay(2027, 10, 28))
    }

    @Test func doneWinsOverEverything() {
        let item = makeTask("a", day: 22, from: (10, 0), to: (11, 0), done: true)
        #expect(TaskPlan(items: [item]).state(of: item, at: cairoAt(22, 10, 30), calendar: taskCairo) == .done)
        #expect(TaskPlan(items: [item]).state(of: item, at: cairoAt(22, 9), calendar: taskCairo) == .done)
    }

    @Test func startBelongsToNowAndEndDoesNot() {
        let item = makeTask("a", day: 22, from: (10, 0), to: (11, 0))
        let plan = TaskPlan(items: [item])
        let state = { (moment: Date) in plan.state(of: item, at: moment, calendar: taskCairo) }
        #expect(state(cairoAt(22, 9, 59)) == .upcoming)
        #expect(state(cairoAt(22, 10)) == .now)
        #expect(state(cairoAt(22, 11).addingTimeInterval(-1)) == .now)
        #expect(state(cairoAt(22, 11)) == .over)
    }

    @Test func dayThatDoesNotExistHasNoIntervalAndIsOver() {
        let item = makeTask("broken", day: 1, from: (10, 0), to: (11, 0), month: 13)
        #expect(item.interval(in: taskCairo) == nil)
        #expect(TaskPlan(items: [item]).state(of: item, at: cairoAt(22, 10), calendar: taskCairo) == .over)
    }

    @Test func taskCodingRoundTrips() throws {
        let item = makeTask("write", day: 22, from: (9, 5), to: (10, 45), done: true)
        let data = try JSONEncoder().encode(item)
        #expect(try JSONDecoder().decode(TaskItem.self, from: data) == item)
    }
}
