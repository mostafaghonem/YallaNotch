import Foundation
import Testing

@testable import NotchCore

struct TaskDraftDayTests {
    private func newDraft(at moment: Date, from: (Int, Int), to: (Int, Int)) -> TaskDraft {
        var draft = TaskDraft(now: moment, calendar: taskCairo)
        draft.title = "Gym"
        draft.setFrom(taskClock(from.0, from.1))
        draft.setTo(taskClock(to.0, to.1))
        return draft
    }

    private func saving(_ draft: TaskDraft, at moment: Date, earlier: Bool = false) -> TaskDraft.Saving? {
        draft.saving(now: moment, calendar: taskCairo, isEarlier: earlier)
    }

    @Test func nothingIsPickedUntilOneIsAndTheRowShowsToday() {
        let now = cairoAt(22, 10, 42)
        let draft = TaskDraft(now: now, calendar: taskCairo)
        #expect(draft.pickedDay == nil)
        #expect(draft.shownDay(now: now, calendar: taskCairo) == taskDay(2026, 12, 22))
    }

    @Test func aPickedDayIsTheShownDayWhateverTheClock() {
        var draft = TaskDraft(now: cairoAt(22, 10), calendar: taskCairo)
        draft.pick(taskDay(2026, 12, 25))
        #expect(draft.pickedDay == taskDay(2026, 12, 25))
        #expect(draft.shownDay(now: cairoAt(23, 3), calendar: taskCairo) == taskDay(2026, 12, 25))
    }

    /// A day the owner picked is kept, so a task for next week is not put on tomorrow because its times are over.
    @Test func aPickedFutureDayIsKeptEvenWhenItsTimesAreOverToday() {
        let now = cairoAt(22, 21)
        var draft = newDraft(at: now, from: (7, 0), to: (8, 0))
        draft.pick(taskDay(2026, 12, 25))
        let result = saving(draft, at: now)
        #expect(result?.task.day == taskDay(2026, 12, 25))
        #expect(result?.isMovedToTomorrow == false)
    }

    @Test func aPickedPastDayIsUsedAsItIs() {
        let now = cairoAt(22, 10)
        var draft = newDraft(at: now, from: (9, 0), to: (10, 0))
        draft.pick(taskDay(2026, 12, 20))
        let result = saving(draft, at: now)
        #expect(result?.task.day == taskDay(2026, 12, 20))
        #expect(result?.isMovedToTomorrow == false)
    }

    @Test func aPickedTodayIsKeptEvenWhenItsTimesAreOver() {
        let now = cairoAt(22, 21)
        var draft = newDraft(at: now, from: (7, 0), to: (8, 0))
        draft.pick(taskDay(2026, 12, 22))
        let result = saving(draft, at: now)
        #expect(result?.task.day == taskDay(2026, 12, 22))
        #expect(result?.isMovedToTomorrow == false)
    }

    @Test func pickingNilGoesBackToTheOldRules() {
        let now = cairoAt(22, 21)
        var draft = newDraft(at: now, from: (7, 0), to: (8, 0))
        draft.pick(taskDay(2026, 12, 25))
        draft.pick(nil)
        #expect(draft.pickedDay == nil)
        let result = saving(draft, at: now)
        #expect(result?.task.day == taskDay(2026, 12, 23))
        #expect(result?.isMovedToTomorrow == true)
    }

    @Test func editingStartsWithNoPickAndShowsTheTasksOwnDay() {
        let draft = TaskDraft(editing: makeTask("Old", day: 21, from: (9, 0), to: (10, 0)))
        #expect(draft.pickedDay == nil)
        #expect(draft.shownDay(now: cairoAt(22, 10), calendar: taskCairo) == taskDay(2026, 12, 21))
    }

    @Test func aPickedDayReplacesTheTasksOwnDayInTheRow() {
        var draft = TaskDraft(editing: makeTask("Old", day: 21, from: (9, 0), to: (10, 0)))
        draft.pick(taskDay(2026, 12, 25))
        #expect(draft.shownDay(now: cairoAt(22, 10), calendar: taskCairo) == taskDay(2026, 12, 25))
    }

    /// Picking the day a task already has counts as a pick, so new times that have passed do not move it.
    @Test func pickingTheDayAnEarlierTaskHasKeepsItThereWhenItsTimesAreOver() {
        var draft = TaskDraft(editing: makeTask("Old", day: 21, from: (9, 0), to: (10, 0)))
        draft.setFrom(taskClock(7, 0))
        draft.pick(taskDay(2026, 12, 21))
        let result = saving(draft, at: cairoAt(22, 10), earlier: true)
        #expect(result?.task.day == taskDay(2026, 12, 21))
        #expect(result?.isMovedToTomorrow == false)
    }

    @Test func withoutAPickTheSameEarlierTaskGoesToTomorrowWhenItsTimesAreOver() {
        var draft = TaskDraft(editing: makeTask("Old", day: 21, from: (9, 0), to: (10, 0)))
        draft.setFrom(taskClock(7, 0))
        #expect(saving(draft, at: cairoAt(22, 10), earlier: true)?.task.day == taskDay(2026, 12, 23))
    }
}
