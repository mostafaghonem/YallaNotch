import Foundation
import Testing
@testable import NotchCore

struct TaskDraftTests {
    private func draft(at moment: Date) -> TaskDraft {
        TaskDraft(now: moment, calendar: taskCairo)
    }

    private func saved(_ draft: TaskDraft, at moment: Date, earlier: Bool = false) -> TaskItem? {
        draft.task(now: moment, calendar: taskCairo, isEarlier: earlier)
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

    /// Just before midnight the next quarter hour is tomorrow's, and must not be saved as this morning.
    @Test func aStartPastMidnightIsForTomorrow() {
        var draft = draft(at: cairoAt(22, 23, 50))
        draft.title = "Call"
        #expect(saved(draft, at: cairoAt(22, 23, 50))?.day == taskDay(2026, 12, 23))
        draft.setFrom(taskClock(23, 55))
        #expect(saved(draft, at: cairoAt(22, 23, 50))?.day == taskDay(2026, 12, 22))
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
    }

    /// A task that began yesterday and still runs stays where it is.
    @Test func newTimesDoNotMoveATaskThatIsNotEarlier() {
        var draft = TaskDraft(editing: makeTask("Night", day: 21, from: (23, 0), to: (11, 0)))
        draft.setTo(taskClock(12, 0))
        #expect(saved(draft, at: cairoAt(22, 10))?.day == taskDay(2026, 12, 21))
    }
}
