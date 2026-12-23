import Foundation
import Testing
@testable import NotchCore

struct TaskAnnouncerTests {
    private func due(
        _ announcer: inout TaskAnnouncer, _ items: [TaskItem], _ moment: Date, _ calendar: Calendar = taskCairo
    ) -> [String] {
        titles(announcer.due(TaskPlan(items: items), now: moment, calendar: calendar))
    }

    @Test func announcesAStartOnce() {
        let items = [makeTask("A", day: 22, from: (10, 0), to: (11, 0))]
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, items, cairoAt(22, 9, 59)) == [])
        #expect(due(&announcer, items, cairoAt(22, 10)) == ["A"])
        #expect(due(&announcer, items, cairoAt(22, 10)) == [])
        #expect(due(&announcer, items, cairoAt(22, 10, 30)) == [])
    }

    @Test func announcesNothingThatStartedBeforeLaunch() {
        let items = [makeTask("A", day: 22, from: (10, 0), to: (11, 0))]
        var announcer = TaskAnnouncer(after: cairoAt(22, 10, 5))
        #expect(due(&announcer, items, cairoAt(22, 10, 30)) == [])
    }

    @Test func announcesTasksThatStartTogetherInOrder() {
        let items = [
            makeTask("Long", day: 22, from: (10, 0), to: (12, 0)),
            makeTask("Short", day: 22, from: (10, 0), to: (10, 30)),
        ]
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, items, cairoAt(22, 10)) == ["Short", "Long"])
    }

    @Test func afterSleepAnnouncesOnlyWhatStillRuns() {
        let items = [
            makeTask("Over", day: 22, from: (10, 0), to: (10, 30)),
            makeTask("Running", day: 22, from: (10, 15), to: (12, 0)),
        ]
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, items, cairoAt(22, 11)) == ["Running"])
    }

    @Test func announcesAStartAcrossMidnight() {
        let items = [makeTask("Night", day: 22, from: (23, 30), to: (1, 0))]
        var announcer = TaskAnnouncer(after: cairoAt(22, 23))
        #expect(due(&announcer, items, cairoAt(23, 0, 10)) == ["Night"])
        #expect(due(&announcer, items, cairoAt(23, 0, 11)) == [])
    }

    @Test func aNewTitleIsNotAnnouncedAgain() {
        var task = makeTask("A", day: 22, from: (10, 0), to: (11, 0))
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, [task], cairoAt(22, 10)) == ["A"])
        task.title = "B"
        #expect(due(&announcer, [task], cairoAt(22, 10, 0)) == [])
    }

    @Test func aStartMovedToTheFutureIsAnnouncedAgain() {
        var task = makeTask("A", day: 22, from: (10, 0), to: (11, 0))
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, [task], cairoAt(22, 10)) == ["A"])
        task.from = taskClock(10, 15)
        #expect(due(&announcer, [task], cairoAt(22, 10, 15)) == ["A"])
    }

    @Test func aTaskUntickedAfterItsStartIsNotAnnounced() {
        var task = makeTask("A", day: 22, from: (10, 0), to: (11, 0), done: true)
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, [task], cairoAt(22, 10)) == [])
        task.isDone = false
        #expect(due(&announcer, [task], cairoAt(22, 10, 1)) == [])
    }

    /// The clock was a day ahead and was corrected: what starts from now on is announced.
    @Test func aClockSetBackDoesNotSilenceWhatFollows() {
        let items = [makeTask("A", day: 22, from: (10, 0), to: (11, 0))]
        var announcer = TaskAnnouncer(after: cairoAt(23, 9))
        #expect(due(&announcer, items, cairoAt(22, 9)) == [])
        #expect(due(&announcer, items, cairoAt(22, 10)) == ["A"])
    }

    @Test func aClockSetBackDoesNotRepeatAnAnnouncement() {
        let items = [makeTask("A", day: 22, from: (10, 0), to: (11, 0))]
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, items, cairoAt(22, 10)) == ["A"])
        #expect(due(&announcer, items, cairoAt(22, 9, 30)) == [])
        #expect(due(&announcer, items, cairoAt(22, 10)) == [])
    }

    /// Flying west, 10:00 comes a second time.
    @Test func anotherTimeZoneDoesNotRepeatAnAnnouncement() {
        let items = [makeTask("A", day: 22, from: (10, 0), to: (11, 0))]
        var announcer = TaskAnnouncer(after: cairoAt(22, 9))
        #expect(due(&announcer, items, cairoAt(22, 10)) == ["A"])
        let tenInLondon = taskMoment(taskLondon, 2026, 12, 22, 10)
        #expect(due(&announcer, items, tenInLondon.addingTimeInterval(-60), taskLondon) == [])
        #expect(due(&announcer, items, tenInLondon, taskLondon) == [])
    }

    /// The alert is dated to the start, so that it counts its two minutes from there. Noticed later,
    /// after sleep, it is dated then, or it would be dropped.
    @Test func datesTheAlertByTheStartUnlessNoticedLate() {
        let start = cairoAt(22, 10)
        #expect(TaskAnnouncer.alertDate(start: start, noticed: start.addingTimeInterval(120)) == start)
        let late = start.addingTimeInterval(121)
        #expect(TaskAnnouncer.alertDate(start: start, noticed: late) == late)
    }

    /// Whether an alert posted at 10:00 for `task` is still true after `change`.
    private func stillNews(_ task: TaskItem, after change: (inout TaskPlan) -> Void, at minute: Int = 1) -> Bool {
        var plan = TaskPlan(items: [task])
        change(&plan)
        return plan.stillStarted(task, at: cairoAt(22, 10, minute), calendar: taskCairo) != nil
    }

    @Test func aStartStaysNewsUntilItsTaskIsTickedDeletedOrMoved() {
        let task = makeTask("walk", day: 22, from: (10, 0), to: (11, 0))
        #expect(stillNews(task) { _ in })
        #expect(stillNews(task) { $0.items[0].title = "run" })
        #expect(!stillNews(task) { $0.items[0].isDone = true })
        #expect(!stillNews(task) { $0.items = [] })
        #expect(!stillNews(task) { $0.items[0].from = taskClock(10, 1) })
        #expect(!stillNews(task) { $0.items[0].day = taskDay(2026, 12, 23) })
        #expect(!stillNews(task) { $0.items[0].to = taskClock(10, 1) })
    }

    /// Whether an alert made at 10:00 for `task` still tells the truth after `change`, at `moment`.
    private func stillAnnounced(
        _ task: TaskItem, at moment: (Int, Int) = (10, 1), after change: (inout TaskPlan) -> Void
    ) -> Bool {
        var plan = TaskPlan(items: [task])
        change(&plan)
        return plan.stillAnnounces(task, at: cairoAt(22, moment.0, moment.1), calendar: taskCairo)
    }

    @Test func anAlertStaysTrueOnlyWhileItsTaskRunsUnderTheSameTitleAndEnd() {
        let task = makeTask("walk", day: 22, from: (10, 0), to: (11, 0))
        #expect(stillAnnounced(task) { _ in })
        #expect(!stillAnnounced(task) { $0.items[0].title = "run" })
        #expect(!stillAnnounced(task) { $0.items[0].to = taskClock(11, 30) })
        #expect(!stillAnnounced(task, at: (11, 1)) { _ in })
        #expect(!stillAnnounced(task) { $0.items[0].isDone = true })
    }
}
