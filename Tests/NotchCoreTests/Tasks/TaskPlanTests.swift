import Foundation
import Testing

@testable import NotchCore

struct TaskPlanTests {
    private let calendar = taskCairo

    @Test func todayHasEveryTaskOfTodayDoneOrNotInStartOrder() {
        let late = makeTask("late", day: 22, from: (15, 0), to: (16, 0))
        let twin2 = makeTask("twin2", day: 22, from: (12, 0), to: (13, 0))
        let early = makeTask("early", day: 22, from: (9, 0), to: (10, 0), done: true)
        let twin1 = makeTask("twin1", day: 22, from: (12, 0), to: (13, 0))
        let short = makeTask("short", day: 22, from: (12, 0), to: (12, 30))
        let old = makeTask("old", day: 21, from: (9, 30), to: (10, 0))
        let plan = TaskPlan(items: [late, twin2, early, twin1, short, old])
        // Same start: the shorter first; same start and end: the order in `items`.
        #expect(titles(plan.today(at: cairoAt(22, 10, 42), calendar: calendar))
            == ["early", "short", "twin2", "twin1", "late"])
        expectTaskSteady(plan, from: cairoAt(22, 10, 42), calendar)
    }

    @Test func todayKeepsYesterdaysTasksWhileTheyRunPastMidnight() {
        let night = makeTask("night", day: 21, from: (23, 0), to: (1, 0))
        let nightDone = makeTask("nightDone", day: 21, from: (23, 30), to: (1, 0), done: true)
        let yesterday = makeTask("yesterday", day: 21, from: (8, 0), to: (9, 0))
        let old = makeTask("old", day: 20, from: (10, 0), to: (11, 0))
        let plan = TaskPlan(items: [night, nightDone, yesterday, old])
        let moment = cairoAt(22, 0, 30)
        #expect(titles(plan.today(at: moment, calendar: calendar)) == ["night", "nightDone"])
        #expect(titles(plan.earlier(at: moment, calendar: calendar)) == ["yesterday", "old"])
        expectTaskSteady(plan, from: moment, calendar)
    }

    @Test func earlierIsNewestDayFirstThenByStartAndNeverHoldsDoneOrRunningTasks() {
        let dayBeforeLate = makeTask("d21Late", day: 21, from: (18, 0), to: (19, 0))
        let dayBefore = makeTask("d20", day: 20, from: (10, 0), to: (11, 0))
        let dayBeforeEarly = makeTask("d21Early", day: 21, from: (8, 0), to: (9, 0))
        let dayBeforeDone = makeTask("d21Done", day: 21, from: (9, 0), to: (10, 0), done: true)
        let plan = TaskPlan(items: [dayBeforeLate, dayBefore, dayBeforeEarly, dayBeforeDone])
        let moment = cairoAt(22, 10, 42)
        #expect(titles(plan.earlier(at: moment, calendar: calendar)) == ["d21Early", "d21Late", "d20"])
        #expect(plan.today(at: moment, calendar: calendar).isEmpty)
        expectTaskSteady(plan, from: moment, calendar)
    }

    @Test func aTaskIsNeverInTodayAndEarlierAtTheSameTime() {
        let night = makeTask("night", day: 21, from: (23, 0), to: (1, 0))
        let yesterday = makeTask("yesterday", day: 21, from: (8, 0), to: (9, 0))
        let plan = TaskPlan(items: [night, yesterday])
        let moment = cairoAt(22, 0, 30)
        let today = Set(plan.today(at: moment, calendar: calendar).map(\.id))
        let earlier = Set(plan.earlier(at: moment, calendar: calendar).map(\.id))
        #expect(today.isDisjoint(with: earlier))
    }

    @Test func homeIsTheRunningTaskThatStartedLast() {
        let a = makeTask("a", day: 22, from: (10, 0), to: (11, 0))
        let b = makeTask("b", day: 22, from: (10, 30), to: (10, 45))
        let c = makeTask("c", day: 22, from: (10, 30), to: (11, 30), done: true)
        let plan = TaskPlan(items: [a, b, c])
        #expect(plan.forHome(at: cairoAt(22, 10, 42), calendar: calendar)?.title == "b")
        expectTaskSteady(plan, from: cairoAt(22, 10, 42), calendar)
    }

    @Test func homeTiesOnStartGoToTheEarlierEnd() {
        let second = makeTask("second", day: 22, from: (10, 30), to: (11, 30))
        let first = makeTask("first", day: 22, from: (10, 30), to: (11, 0))
        let plan = TaskPlan(items: [second, first])
        #expect(plan.forHome(at: cairoAt(22, 10, 42), calendar: calendar)?.title == "first")
    }

    @Test func homeTiesOnStartAndEndGoToTheFirstInItems() {
        let x = makeTask("x", day: 22, from: (10, 30), to: (11, 0))
        let y = makeTask("y", day: 22, from: (10, 30), to: (11, 0))
        let plan = TaskPlan(items: [x, y])
        #expect(plan.forHome(at: cairoAt(22, 10, 42), calendar: calendar)?.title == "x")
        #expect(TaskPlan(items: [y, x]).forHome(at: cairoAt(22, 10, 42), calendar: calendar)?.title == "y")
    }

    @Test func overlappingTasksAreAllTodayAndTheLatestStartedIsHome() {
        let a = makeTask("A", day: 22, from: (9, 0), to: (12, 0))
        let b = makeTask("B", day: 22, from: (10, 0), to: (11, 0))
        let c = makeTask("C", day: 22, from: (10, 30), to: (10, 45))
        let plan = TaskPlan(items: [a, b, c])
        let moment = cairoAt(22, 10, 40)
        #expect(titles(plan.today(at: moment, calendar: calendar)) == ["A", "B", "C"])
        #expect(plan.forHome(at: moment, calendar: calendar)?.title == "C")
        expectTaskSteady(plan, from: moment, calendar)
    }

    @Test func homeTakesAnUndoneTaskStartingWithinSixtyMinutesInclusive() {
        let soon = makeTask("soon", day: 22, from: (11, 42), to: (12, 0))
        let plan = TaskPlan(items: [soon])
        #expect(plan.forHome(at: cairoAt(22, 10, 42), calendar: calendar)?.title == "soon")
        #expect(plan.forHome(at: cairoAt(22, 10, 42).addingTimeInterval(-1), calendar: calendar) == nil)
        expectTaskSteady(plan, from: cairoAt(22, 10, 42).addingTimeInterval(-1), calendar)
    }

    @Test func homeTakesTheSoonestUpcomingTask() {
        let later = makeTask("later", day: 22, from: (11, 30), to: (12, 0))
        let soonest = makeTask("soonest", day: 22, from: (11, 0), to: (11, 30))
        let plan = TaskPlan(items: [later, soonest])
        #expect(plan.forHome(at: cairoAt(22, 10, 42), calendar: calendar)?.title == "soonest")
    }

    @Test func homePrefersARunningTaskToAnUpcomingOne() {
        let upcoming = makeTask("upcoming", day: 22, from: (11, 0), to: (11, 30))
        let running = makeTask("running", day: 22, from: (10, 0), to: (11, 0))
        let plan = TaskPlan(items: [upcoming, running])
        #expect(plan.forHome(at: cairoAt(22, 10, 42), calendar: calendar)?.title == "running")
    }

    @Test func homeLooksAtTomorrowsEarlyTaskFromSixtyMinutesBeforeMidnight() {
        let tomorrow = makeTask("tomorrow", day: 23, from: (0, 10), to: (0, 30))
        let plan = TaskPlan(items: [tomorrow])
        #expect(plan.forHome(at: cairoAt(22, 22), calendar: calendar) == nil)
        #expect(plan.forHome(at: cairoAt(22, 23, 30), calendar: calendar)?.title == "tomorrow")
        #expect(plan.today(at: cairoAt(22, 23, 30), calendar: calendar).isEmpty)
    }

    @Test func startedIsUndoneStartingAfterTheFirstTimeAndStillRunningAtTheSecond() {
        let run = makeTask("run", day: 22, from: (10, 0), to: (11, 0))
        let plan = TaskPlan(items: [run])
        // Asleep from 09:00 to 10:30: the task is still running, so it is announced.
        #expect(titles(plan.started(after: cairoAt(22, 9), upTo: cairoAt(22, 10, 30), calendar: calendar)) == ["run"])
        // The start equal to `after` is excluded.
        #expect(plan.started(after: cairoAt(22, 10), upTo: cairoAt(22, 10, 30), calendar: calendar).isEmpty)
        // The start equal to `upTo` is included.
        #expect(titles(plan.started(after: cairoAt(22, 9), upTo: cairoAt(22, 10), calendar: calendar)) == ["run"])
        // The end equal to `upTo` is excluded, and a task that is over is not announced.
        #expect(plan.started(after: cairoAt(22, 9), upTo: cairoAt(22, 11), calendar: calendar).isEmpty)
        #expect(plan.started(after: cairoAt(22, 9), upTo: cairoAt(22, 11, 30), calendar: calendar).isEmpty)
    }

    @Test func startedIsEmptyWhenUpToIsNotLaterThanAfter() {
        let run = makeTask("run", day: 22, from: (10, 0), to: (11, 0))
        let plan = TaskPlan(items: [run])
        #expect(plan.started(after: cairoAt(22, 10, 30), upTo: cairoAt(22, 10, 30), calendar: calendar).isEmpty)
        #expect(plan.started(after: cairoAt(22, 10, 30), upTo: cairoAt(22, 10), calendar: calendar).isEmpty)
    }

    @Test func startedLeavesOutDoneTasksAndSortsAsToday() {
        let late = makeTask("late", day: 22, from: (10, 0), to: (10, 45))
        let early = makeTask("early", day: 22, from: (10, 0), to: (10, 40))
        let done = makeTask("done", day: 22, from: (10, 0), to: (11, 0), done: true)
        let plan = TaskPlan(items: [late, done, early])
        #expect(titles(plan.started(after: cairoAt(22, 9), upTo: cairoAt(22, 10, 30), calendar: calendar)) == ["early", "late"])
    }

    @Test func nextChangeIsStrictlyAfterAStartSixtyMinutesEarlierAndAnEnd() {
        let plan = TaskPlan(items: [makeTask("a", day: 22, from: (11, 0), to: (12, 0))])
        // 60 minutes before 11:00 is 10:00, which is not strictly after 10:00.
        #expect(plan.nextChange(after: cairoAt(22, 10), calendar: calendar) == cairoAt(22, 11))
        #expect(plan.nextChange(after: cairoAt(22, 9, 59), calendar: calendar) == cairoAt(22, 10))
        #expect(plan.nextChange(after: cairoAt(22, 10, 30), calendar: calendar) == cairoAt(22, 11))
        #expect(plan.nextChange(after: cairoAt(22, 11), calendar: calendar) == cairoAt(22, 12))
        expectTaskSteady(plan, from: cairoAt(22, 9, 59), calendar)
        expectTaskSteady(plan, from: cairoAt(22, 10, 30), calendar)
        expectTaskSteady(plan, from: cairoAt(22, 11), calendar)
    }

    @Test func doneTasksDoNotCountAsChangesExceptTheNextDay() {
        let plan = TaskPlan(items: [makeTask("a", day: 22, from: (11, 0), to: (12, 0), done: true)])
        #expect(plan.nextChange(after: cairoAt(22, 10), calendar: calendar) == cairoAt(23, 0))
    }

    @Test func nextChangeIsTheStartOfTheNextDayInTheCalendar() {
        let plan = TaskPlan(items: [])
        #expect(plan.nextChange(after: cairoAt(22, 10), calendar: calendar) == cairoAt(23, 0))
        // On the clock-change day the day starts at 01:00, and the next day starts at midnight.
        let spring = taskMoment(taskCairo, 2027, 4, 30, 2, 0)
        #expect(plan.nextChange(after: spring, calendar: calendar) == taskMoment(taskCairo, 2027, 5, 1))
    }

    /// The brief's rule leaves done tasks out of `nextChange`, but a done task from yesterday that is still
    /// running is in `today` until it ends. So the answer changes at 01:00 and `nextChange` does not say so.
    /// Reported in the commit message, not resolved here.
    @Test func aDoneTaskThatRanPastMidnightLeavesTodayAtItsEnd() {
        let plan = TaskPlan(items: [makeTask("doneNight", day: 22, from: (23, 0), to: (1, 0), done: true)])
        #expect(plan.nextChange(after: cairoAt(22, 23, 30), calendar: calendar) == cairoAt(23, 0))
        #expect(plan.nextChange(after: cairoAt(23, 0, 30), calendar: calendar) == cairoAt(23, 1))
        expectTaskSteady(plan, from: cairoAt(23, 0, 30), calendar)
        #expect(titles(plan.today(at: cairoAt(23, 0, 59), calendar: calendar)) == ["doneNight"])
        #expect(plan.today(at: cairoAt(23, 1), calendar: calendar).isEmpty)
    }

    @Test func withoutOldDoneDropsOldDoneTasksThatAreNotRunning() {
        let oldDone = makeTask("oldDone", day: 20, from: (10, 0), to: (11, 0), done: true)
        let oldOpen = makeTask("oldOpen", day: 20, from: (10, 0), to: (11, 0))
        let nightDone = makeTask("nightDone", day: 21, from: (23, 0), to: (1, 0), done: true)
        let todayDone = makeTask("todayDone", day: 22, from: (9, 0), to: (10, 0), done: true)
        let plan = TaskPlan(items: [oldDone, oldOpen, nightDone, todayDone])
        #expect(titles(plan.withoutOldDone(at: cairoAt(22, 0, 30), calendar: calendar).items)
            == ["oldOpen", "nightDone", "todayDone"])
        #expect(titles(plan.withoutOldDone(at: cairoAt(22, 1), calendar: calendar).items)
            == ["oldOpen", "todayDone"])
    }

    @Test func theSameWallClockTimeIsTheSameAnswerInCairoAndLondon() {
        let meeting = makeTask("meeting", day: 22, from: (15, 0), to: (16, 0))
        let plan = TaskPlan(items: [meeting])
        // 15:30 in each zone is the same wall-clock moment, so the answer is the same.
        #expect(plan.state(of: meeting, at: taskMoment(taskCairo, 2026, 12, 22, 15, 30), calendar: taskCairo) == .now)
        #expect(plan.state(of: meeting, at: taskMoment(taskLondon, 2026, 12, 22, 15, 30), calendar: taskLondon) == .now)
        // 13:30 UTC is 15:30 in Cairo but 13:30 in London, where the meeting is still 90 minutes away.
        let utcMoment = taskMoment(taskUTC, 2026, 12, 22, 13, 30)
        #expect(plan.state(of: meeting, at: utcMoment, calendar: taskCairo) == .now)
        #expect(plan.state(of: meeting, at: utcMoment, calendar: taskLondon) == .upcoming)
        #expect(plan.forHome(at: utcMoment, calendar: taskLondon) == nil)
    }

    @Test func overnightTaskSeenFromBeforeItStartsToAfterItEnds() {
        let night = makeTask("night", day: 22, from: (23, 0), to: (1, 0))
        let plan = TaskPlan(items: [night])

        let before = cairoAt(22, 22, 59)
        #expect(plan.state(of: night, at: before, calendar: calendar) == .upcoming)
        #expect(titles(plan.today(at: before, calendar: calendar)) == ["night"])
        #expect(plan.forHome(at: before, calendar: calendar)?.title == "night")
        expectTaskSteady(plan, from: before, calendar)

        let start = cairoAt(22, 23)
        #expect(plan.state(of: night, at: start, calendar: calendar) == .now)
        #expect(titles(plan.today(at: start, calendar: calendar)) == ["night"])
        expectTaskSteady(plan, from: start, calendar)

        let past = cairoAt(23, 0, 30)
        #expect(plan.state(of: night, at: past, calendar: calendar) == .now)
        #expect(titles(plan.today(at: past, calendar: calendar)) == ["night"])
        #expect(plan.earlier(at: past, calendar: calendar).isEmpty)
        #expect(plan.forHome(at: past, calendar: calendar)?.title == "night")
        expectTaskSteady(plan, from: past, calendar)

        let end = cairoAt(23, 1)
        #expect(plan.state(of: night, at: end, calendar: calendar) == .over)
        #expect(plan.today(at: end, calendar: calendar).isEmpty)
        #expect(titles(plan.earlier(at: end, calendar: calendar)) == ["night"])
        #expect(plan.forHome(at: end, calendar: calendar) == nil)
        expectTaskSteady(plan, from: end, calendar)
    }

    @Test func aTaskInsideTheClockGapIsRunningAtItsAdjustedTimes() {
        let gap = makeTask("gap", day: 30, from: (0, 15), to: (0, 45), month: 4, year: 2027)
        let morning = makeTask("morning", day: 30, from: (9, 0), to: (10, 0), month: 4, year: 2027)
        let plan = TaskPlan(items: [gap, morning])
        let moment = taskMoment(taskCairo, 2027, 4, 30, 1, 20)
        #expect(plan.state(of: gap, at: moment, calendar: calendar) == .now)
        #expect(titles(plan.today(at: moment, calendar: calendar)) == ["gap", "morning"])
        // The gap task runs 01:15 to 01:45 after the clocks move, so that is the next change.
        #expect(plan.nextChange(after: moment, calendar: calendar) == taskMoment(taskCairo, 2027, 4, 30, 1, 45))
        expectTaskSteady(plan, from: moment, calendar)
    }

    @Test func theAnswersAreTheSameInAnIslamicCalendarInCairo() {
        let night = makeTask("night", day: 22, from: (23, 0), to: (1, 0))
        let midday = makeTask("midday", day: 22, from: (12, 0), to: (13, 0))
        let tomorrow = makeTask("tomorrow", day: 23, from: (0, 10), to: (0, 30))
        let plan = TaskPlan(items: [night, midday, tomorrow])
        let moments = [
            cairoAt(22, 10, 42), cairoAt(22, 22, 59), cairoAt(22, 23), cairoAt(23, 0, 30),
            cairoAt(23, 1), cairoAt(22, 23, 30),
        ]
        for moment in moments {
            #expect(taskAnswers(plan, at: moment, taskIslamic) == taskAnswers(plan, at: moment, taskCairo))
            expectTaskSteady(plan, from: moment, taskIslamic)
        }
    }
}

struct TaskPlanLaterTests {
    private let calendar = taskCairo

    /// Every later task, done or not, once per day nearest first, in the order of the day list.
    @Test func groupsEveryLaterTaskByDayNearestFirst() {
        let plan = TaskPlan(items: [
            makeTask("Late", day: 25, from: (7, 0), to: (8, 0)),
            makeTask("Today", day: 22, from: (9, 0), to: (10, 0)),
            makeTask("Second", day: 23, from: (9, 0), to: (10, 0)),
            makeTask("First done", day: 23, from: (7, 0), to: (8, 0), done: true),
            makeTask("Old", day: 21, from: (9, 0), to: (10, 0)),
            makeTask("Late too", day: 25, from: (6, 0), to: (6, 30)),
        ])
        let groups = plan.later(at: cairoAt(22, 12), calendar: calendar)
        #expect(groups.map(\.day) == [taskDay(2026, 12, 23), taskDay(2026, 12, 25)])
        #expect(groups.map { titles($0.tasks) } == [["First done", "Second"], ["Late too", "Late"]])
        #expect(groups.map(\.id) == groups.map(\.day))
    }

    @Test func noLaterTaskMeansNoGroups() {
        let plan = TaskPlan(items: [makeTask("Today", day: 22, from: (9, 0), to: (10, 0))])
        #expect(plan.later(at: cairoAt(22, 12), calendar: calendar).isEmpty)
        #expect(TaskPlan(items: []).later(at: cairoAt(22, 12), calendar: calendar).isEmpty)
    }

    @Test func crossesTheEndOfAMonthAndOfAYear() {
        let plan = TaskPlan(items: [
            makeTask("nye", day: 31, from: (23, 0), to: (0, 30)),
            makeTask("new year", day: 1, from: (9, 0), to: (10, 0), month: 1, year: 2027),
            makeTask("february", day: 1, from: (9, 0), to: (10, 0), month: 2, year: 2027),
        ])
        let groups = plan.later(at: taskMoment(taskCairo, 2026, 12, 31, 12), calendar: calendar)
        #expect(groups.map(\.day) == [taskDay(2027, 1, 1), taskDay(2027, 2, 1)])
    }

    @Test func aLeapDayIsALaterDay() {
        let plan = TaskPlan(items: [
            makeTask("after", day: 1, from: (9, 0), to: (10, 0), month: 3, year: 2028),
            makeTask("leap", day: 29, from: (9, 0), to: (10, 0), month: 2, year: 2028),
        ])
        let groups = plan.later(at: taskMoment(taskCairo, 2028, 2, 28, 12), calendar: calendar)
        #expect(groups.map(\.day) == [taskDay(2028, 2, 29), taskDay(2028, 3, 1)])
    }

    /// The clocks move forward at midnight on 24 April 2026: the day's tasks are all there, and no day repeats.
    @Test func aClockChangeHidesAndRepeatsNoLaterDay() {
        let plan = TaskPlan(items: [
            makeTask("gap", day: 24, from: (0, 30), to: (0, 45), month: 4, year: 2026),
            makeTask("day", day: 24, from: (9, 0), to: (10, 0), month: 4, year: 2026),
            makeTask("next", day: 25, from: (9, 0), to: (10, 0), month: 4, year: 2026),
        ])
        let moment = taskMoment(taskCairo, 2026, 4, 23, 12)
        let groups = plan.later(at: moment, calendar: calendar)
        #expect(groups.map(\.day) == [taskDay(2026, 4, 24), taskDay(2026, 4, 25)])
        #expect(groups.map { titles($0.tasks) } == [["gap", "day"], ["next"]])
        expectTaskSteady(plan, from: moment, calendar)
    }

    @Test func theIslamicCalendarInCairoGivesTheSameGroups() {
        let plan = TaskPlan(items: [
            makeTask("Gym", day: 23, from: (7, 0), to: (8, 0)),
            makeTask("Call", day: 24, from: (9, 0), to: (10, 0)),
        ])
        let moment = cairoAt(22, 23, 30)
        #expect(plan.later(at: moment, calendar: taskIslamic) == plan.later(at: moment, calendar: taskCairo))
        #expect(plan.later(at: moment, calendar: taskIslamic).count == 2)
        expectTaskSteady(plan, from: moment, taskIslamic)
    }
}

struct TaskHomeListTests {
    private let calendar = taskCairo

    /// Five tasks of 22 December: a 06-07, b 08-09, c 10-11, d 12-13, e 14-15.
    private func day(done index: Int? = nil) -> TaskPlan {
        let spans: [(Int, Int)] = [(6, 7), (8, 9), (10, 11), (12, 13), (14, 15)]
        return TaskPlan(items: spans.enumerated().map { offset, span in
            makeTask(["a", "b", "c", "d", "e"][offset], day: 22, from: (span.0, 0), to: (span.1, 0), done: offset == index)
        })
    }

    private func list(_ plan: TaskPlan, _ hour: Int, _ minute: Int = 0, limit: Int) -> TaskPlan.HomeList {
        plan.homeList(at: cairoAt(22, hour, minute), calendar: calendar, limit: limit)
    }

    @Test func whenAllFitAllAreShown() {
        let plan = day()
        let home = list(plan, 10, 30, limit: 5)
        #expect(titles(home.tasks) == ["a", "b", "c", "d", "e"])
        #expect(home.hidden == 0)
        #expect(home.total == 5)
        #expect(titles(list(plan, 10, 30, limit: 6).tasks) == ["a", "b", "c", "d", "e"])
    }

    @Test func aWindowAtTheStartWhenTheFirstIsNow() {
        let home = list(day(), 6, 30, limit: 2)
        #expect(titles(home.tasks) == ["a", "b"])
        #expect(home.hidden == 3)
    }

    @Test func aWindowInTheMiddleStartsAtTheRunningTask() {
        let plan = day()
        let home = list(plan, 10, 30, limit: 2)
        #expect(titles(home.tasks) == ["c", "d"])
        #expect(home.hidden == 3)
        expectTaskSteady(plan, from: cairoAt(22, 10, 30), calendar)
    }

    /// Only a window of full size is shown, so with the last task running the one before it is shown too.
    @Test func aWindowAtTheEndMovesBackSoItIsFull() {
        let plan = day()
        #expect(titles(list(plan, 14, 30, limit: 2).tasks) == ["d", "e"])
        #expect(list(plan, 14, 30, limit: 2).hidden == 3)
        expectTaskSteady(plan, from: cairoAt(22, 14, 30), calendar)
    }

    @Test func aWindowStartsAtTheNextTaskWhenNoneIsRunning() {
        let plan = day()
        #expect(titles(list(plan, 9, 30, limit: 2).tasks) == ["c", "d"])
        expectTaskSteady(plan, from: cairoAt(22, 9, 30), calendar)
    }

    @Test func aDoneTaskThatIsNowIsNotTheStartOfTheWindow() {
        let home = list(day(done: 2), 10, 30, limit: 2)
        #expect(titles(home.tasks) == ["d", "e"])
        #expect(home.done == 1)
        #expect(home.total == 5)
    }

    @Test func afterTheLastTaskTheLastOnesAreShown() {
        #expect(titles(list(day(), 16, 0, limit: 2).tasks) == ["d", "e"])
    }

    @Test func whenAllAreDoneTheLastOnesAreShownAndTheCountIsFull() {
        let plan = TaskPlan(items: day().items.map { task in
            var done = task
            done.isDone = true
            return done
        })
        let home = list(plan, 10, 30, limit: 2)
        #expect(titles(home.tasks) == ["d", "e"])
        #expect(home.done == 5)
        #expect(home.total == 5)
        #expect(home.hidden == 3)
    }

    @Test func aLimitBelowOneShowsNoTasksButTheCounts() {
        let home = list(day(done: 0), 10, 30, limit: 0)
        #expect(home.tasks.isEmpty)
        #expect(home.hidden == 5)
        #expect(home.done == 1)
        #expect(home.total == 5)
        #expect(list(day(), 10, 30, limit: -3).tasks.isEmpty)
    }

    @Test func aLimitOfOneShowsOneTask() {
        let home = list(day(), 10, 30, limit: 1)
        #expect(titles(home.tasks) == ["c"])
        #expect(home.hidden == 4)
    }

    @Test func noTasksTodayGivesNothingEvenWhenThereAreLaterOnes() {
        let plan = TaskPlan(items: [makeTask("tomorrow", day: 23, from: (9, 0), to: (10, 0))])
        for limit in [0, 1, 3] {
            let home = list(plan, 12, limit: limit)
            #expect(home.tasks.isEmpty)
            #expect(home.hidden == 0)
            #expect(home.done == 0)
            #expect(home.total == 0)
        }
    }

    /// A task of yesterday that runs past midnight is in today's list, so it counts and it can be shown.
    @Test func aTaskOfYesterdayThatStillRunsIsCountedAndShown() {
        let plan = TaskPlan(items: [
            makeTask("night", day: 21, from: (23, 0), to: (1, 0)),
            makeTask("morning", day: 22, from: (6, 0), to: (7, 0)),
        ])
        let home = plan.homeList(at: cairoAt(22, 0, 30), calendar: calendar, limit: 1)
        #expect(titles(home.tasks) == ["night"])
        #expect(home.hidden == 1)
        #expect(home.total == 2)
        expectTaskSteady(plan, from: cairoAt(22, 0, 30), calendar)
    }

    @Test func theIslamicCalendarInCairoGivesTheSameWindow() {
        let plan = day()
        let moment = cairoAt(22, 10, 30)
        let islamic = plan.homeList(at: moment, calendar: taskIslamic, limit: 2)
        #expect(islamic == plan.homeList(at: moment, calendar: taskCairo, limit: 2))
    }

    /// On 24 April 2026 in Cairo the day is 23 hours long; the window still starts at the next task.
    @Test func aDayWithAClockChangeGivesAFullWindow() {
        let plan = TaskPlan(items: [
            makeTask("one", day: 24, from: (9, 0), to: (10, 0), month: 4, year: 2026),
            makeTask("two", day: 24, from: (11, 0), to: (12, 0), month: 4, year: 2026),
            makeTask("three", day: 24, from: (13, 0), to: (14, 0), month: 4, year: 2026),
        ])
        let moment = taskMoment(taskCairo, 2026, 4, 24, 10, 30)
        let home = plan.homeList(at: moment, calendar: calendar, limit: 2)
        #expect(titles(home.tasks) == ["two", "three"])
        #expect(home.hidden == 1)
    }

    /// The last task runs into the next year, so the window and the count use the year's last day.
    @Test func aTaskRunningAcrossTheYearEndIsInTheWindow() {
        let plan = TaskPlan(items: [
            makeTask("evening", day: 31, from: (20, 0), to: (21, 0)),
            makeTask("night", day: 31, from: (23, 0), to: (1, 0)),
        ])
        let moment = taskMoment(taskCairo, 2026, 12, 31, 23, 30)
        let home = plan.homeList(at: moment, calendar: calendar, limit: 1)
        #expect(titles(home.tasks) == ["night"])
        #expect(home.hidden == 1)
        expectTaskSteady(plan, from: moment, calendar)
    }

    /// A task ticked on Home keeps its place, although the window would now start further on.
    @Test func keptTasksStayInTheirPlacesAfterATick() {
        let plan = day(done: 2)
        let moment = cairoAt(22, 10, 30)
        #expect(titles(plan.homeList(at: moment, calendar: calendar, limit: 2).tasks) == ["d", "e"])
        let kept = [plan.items[2].id, plan.items[3].id]
        let home = plan.homeList(at: moment, calendar: calendar, limit: 2, keeping: kept)
        #expect(titles(home.tasks) == ["c", "d"])
        #expect(home.hidden == 3)
        #expect(home.done == 1)
        #expect(home.total == 5)
    }

    @Test func keptTasksThatAreGoneAreNotShownAndNoneLeftMeansAFreshWindow() {
        let plan = day()
        let moment = cairoAt(22, 10, 30)
        let some = plan.homeList(at: moment, calendar: calendar, limit: 2, keeping: [plan.items[0].id, UUID()])
        #expect(titles(some.tasks) == ["a"])
        #expect(some.hidden == 4)
        let none = plan.homeList(at: moment, calendar: calendar, limit: 2, keeping: [UUID()])
        #expect(titles(none.tasks) == ["c", "d"])
    }
}
