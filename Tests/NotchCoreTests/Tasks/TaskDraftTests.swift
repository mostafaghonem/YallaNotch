import Foundation
import Testing
@testable import NotchCore

struct TaskDraftTests {
    private func draft(at moment: Date) -> TaskDraft {
        TaskDraft(now: moment, calendar: taskCairo)
    }

    private func saved(_ draft: TaskDraft, at moment: Date, earlier: Bool = false) -> TaskItem? {
        draft.saving(now: moment, calendar: taskCairo, isEarlier: earlier)?.task
    }

    private func moved(_ draft: TaskDraft, at moment: Date, earlier: Bool = false) -> Bool? {
        draft.saving(now: moment, calendar: taskCairo, isEarlier: earlier)?.isMovedToTomorrow
    }

    private func newDraft(at moment: Date, from: (Int, Int), to: (Int, Int)) -> TaskDraft {
        var draft = draft(at: moment)
        draft.title = "Gym"
        draft.setFrom(taskClock(from.0, from.1))
        draft.setTo(taskClock(to.0, to.1))
        return draft
    }

    @Test(arguments: [
        ((10, 42), (10, 45), (11, 45)),
        ((10, 45), (11, 0), (12, 0)),
        ((23, 20), (23, 30), (0, 30)),
        ((23, 50), (0, 0), (1, 0)),
    ])
    func startsAtTheNextQuarterHourForAnHour(now: (Int, Int), from: (Int, Int), to: (Int, Int)) {
        let draft = draft(at: cairoAt(22, now.0, now.1))
        #expect(draft.from == taskClock(from.0, from.1))
        #expect(draft.to == taskClock(to.0, to.1))
    }

    @Test func aNewTaskIsForToday() {
        var draft = draft(at: cairoAt(22, 10, 42))
        draft.title = "Call"
        let task = saved(draft, at: cairoAt(22, 10, 43))
        #expect(task?.day == taskDay(2026, 12, 22))
        #expect(task?.title == "Call")
        #expect(task?.isDone == false)
    }

    /// A new task that would be over at once is meant for tomorrow. Hours of today and of the night.
    @Test(arguments: [(21, (7, 0), (8, 0)), (22, (0, 30), (1, 0))])
    func aNewTaskWhoseTimeHasPassedIsForTomorrow(hour: Int, from: (Int, Int), to: (Int, Int)) {
        let now = cairoAt(22, hour)
        let draft = newDraft(at: now, from: from, to: to)
        #expect(saved(draft, at: now)?.day == taskDay(2026, 12, 23))
        #expect(moved(draft, at: now) == true)
    }

    @Test func theDefaultJustBeforeMidnightIsForTomorrow() {
        var draft = draft(at: cairoAt(22, 23, 50))
        draft.title = "Call"
        #expect(saved(draft, at: cairoAt(22, 23, 50))?.day == taskDay(2026, 12, 23))
        #expect(moved(draft, at: cairoAt(22, 23, 50)) == true)
    }

    @Test(arguments: [((23, 0), (1, 0)), ((23, 30), (23, 55)), ((23, 55), (0, 30))])
    func aNewTaskThatRunsOrIsToComeStaysToday(from: (Int, Int), to: (Int, Int)) {
        let now = cairoAt(22, 23, 50)
        let draft = newDraft(at: now, from: from, to: to)
        #expect(saved(draft, at: now)?.day == taskDay(2026, 12, 22))
        #expect(moved(draft, at: now) == false)
    }

    @Test func aNewTaskThatEndsExactlyNowIsForTomorrow() {
        let now = cairoAt(22, 8)
        #expect(saved(newDraft(at: now, from: (7, 0), to: (8, 0)), at: now)?.day == taskDay(2026, 12, 23))
        #expect(saved(newDraft(at: now, from: (7, 0), to: (8, 1)), at: now)?.day == taskDay(2026, 12, 22))
    }

    @Test func aTitleOfOnlySpacesIsNotSaved() {
        for title in ["", "   ", "\n\t", "\u{200F} \u{2069}"] {
            var draft = draft(at: cairoAt(22, 10))
            draft.title = title
            #expect(saved(draft, at: cairoAt(22, 10)) == nil, "\(title.unicodeScalars.map(\.value))")
        }
    }

    @Test func aTitleIsTrimmedToOneLineOfAReasonableLength() {
        #expect(TaskDraft.cleaned("  Call\nthe\r\nbank  ") == "Call the bank")
        #expect(TaskDraft.cleaned(String(repeating: "ا", count: 500))?.count == 200)
        #expect(TaskDraft.cleaned("👨‍👩‍👧 dinner") == "👨‍👩‍👧 dinner")
    }

    @Test func movingTheStartKeepsTheLength() {
        var draft = draft(at: cairoAt(22, 10, 42))
        draft.setTo(taskClock(12, 15))
        draft.setFrom(taskClock(23, 0))
        #expect(draft.to == taskClock(0, 30))
    }

    @Test func movingTheStartOfAWholeDayKeepsItWhole() {
        var draft = draft(at: cairoAt(22, 10, 42))
        draft.setTo(taskClock(10, 45))
        draft.setFrom(taskClock(9, 0))
        #expect(draft.to == taskClock(9, 0))
    }

    @Test func editingKeepsWhatTheTaskIs() {
        let task = makeTask("Old", day: 21, from: (9, 0), to: (10, 0), done: true)
        var draft = TaskDraft(editing: task)
        #expect(draft.title == "Old")
        #expect(draft.editing == task.id)
        draft.title = "New"
        let result = saved(draft, at: cairoAt(22, 10), earlier: true)
        #expect(result?.id == task.id)
        #expect(result?.day == taskDay(2026, 12, 21))
        #expect(result?.isDone == true)
    }

    @Test func aTickMadeWhileEditingIsKept() {
        var draft = TaskDraft(editing: makeTask("Old", day: 22, from: (9, 0), to: (10, 0)))
        draft.noteDone(true)
        #expect(saved(draft, at: cairoAt(22, 10))?.isDone == true)
    }

    @Test func newTimesBringAnEarlierTaskToToday() {
        var draft = TaskDraft(editing: makeTask("Old", day: 21, from: (9, 0), to: (10, 0)))
        draft.setFrom(taskClock(15, 0))
        #expect(saved(draft, at: cairoAt(22, 10), earlier: true)?.day == taskDay(2026, 12, 22))
        #expect(moved(draft, at: cairoAt(22, 10), earlier: true) == false)
    }

    @Test func newTimesThatHavePassedSendAnEarlierTaskToTomorrow() {
        var draft = TaskDraft(editing: makeTask("Old", day: 21, from: (9, 0), to: (10, 0)))
        draft.setFrom(taskClock(7, 0))
        #expect(saved(draft, at: cairoAt(22, 10), earlier: true)?.day == taskDay(2026, 12, 23))
        #expect(moved(draft, at: cairoAt(22, 10), earlier: true) == true)
    }

    @Test func aTaskOfTodayGivenTimesThatHavePassedStaysToday() {
        var draft = TaskDraft(editing: makeTask("Gym", day: 22, from: (18, 0), to: (19, 0)))
        draft.setFrom(taskClock(7, 0))
        #expect(saved(draft, at: cairoAt(22, 21))?.day == taskDay(2026, 12, 22))
        #expect(moved(draft, at: cairoAt(22, 21)) == false)
    }

    @Test func aTaskOfTomorrowKeepsItsDayAndSaysNothing() {
        var draft = TaskDraft(editing: makeTask("Gym", day: 23, from: (7, 0), to: (8, 0)))
        draft.title = "Swim"
        #expect(saved(draft, at: cairoAt(22, 21))?.day == taskDay(2026, 12, 23))
        #expect(moved(draft, at: cairoAt(22, 21)) == false)
    }

    /// A task that began yesterday and still runs stays where it is.
    @Test func newTimesDoNotMoveATaskThatIsNotEarlier() {
        var draft = TaskDraft(editing: makeTask("Night", day: 21, from: (23, 0), to: (11, 0)))
        draft.setTo(taskClock(12, 0))
        #expect(saved(draft, at: cairoAt(22, 10))?.day == taskDay(2026, 12, 21))
    }

    /// At midnight it is a task of today like any other, and its start is announced.
    @Test func aTaskForTomorrowIsOfTodayAfterMidnightAndAnnouncedAtItsStart() throws {
        let task = try #require(saved(newDraft(at: cairoAt(22, 21), from: (7, 0), to: (8, 0)), at: cairoAt(22, 21)))
        let plan = TaskPlan(items: [task])
        var announcer = TaskAnnouncer(after: cairoAt(22, 21))
        #expect(titles(plan.later(at: cairoAt(22, 23, 59), calendar: taskCairo).flatMap(\.tasks)) == ["Gym"])
        #expect(plan.today(at: cairoAt(22, 23, 59), calendar: taskCairo).isEmpty)
        #expect(titles(plan.today(at: cairoAt(23, 0), calendar: taskCairo)) == ["Gym"])
        #expect(plan.later(at: cairoAt(23, 0), calendar: taskCairo).isEmpty)
        #expect(announcer.due(plan, now: cairoAt(23, 0), calendar: taskCairo).isEmpty)
        #expect(titles(announcer.due(plan, now: cairoAt(23, 7), calendar: taskCairo)) == ["Gym"])
    }
}
