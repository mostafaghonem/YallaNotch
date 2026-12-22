import Foundation
import Testing
@testable import NotchCore

struct PresentationMachineTests {
    typealias Event = PresentationMachine.Event

    let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    private func machine(_ events: [Event], opensOnHover: Bool = true) -> PresentationMachine {
        var machine = PresentationMachine(opensOnHover: opensOnHover)
        for event in events { machine.handle(event, now: start) }
        return machine
    }

    @Test func startsClosedAndIdle() {
        let machine = PresentationMachine()
        #expect(!machine.isExpanded)
        #expect(machine.deadline == nil)
        #expect(machine.opensOnHover)
    }

    @Test func hoverOpensAfter150Milliseconds() {
        var machine = machine([.pointerEntered])
        #expect(!machine.isExpanded)
        #expect(machine.deadline == at(0.15))
        machine.handle(.deadlineReached, now: at(0.149))
        #expect(!machine.isExpanded)
        #expect(machine.deadline == at(0.15))
        machine.handle(.deadlineReached, now: at(0.15))
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func leavingClosesAfter350Milliseconds() {
        var machine = machine([.clicked, .pointerExited])
        #expect(machine.isExpanded)
        #expect(machine.deadline == at(0.35))
        machine.handle(.deadlineReached, now: at(0.349))
        #expect(machine.isExpanded)
        #expect(machine.deadline == at(0.35))
        machine.handle(.deadlineReached, now: at(0.35))
        #expect(!machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func reEnteringCancelsClosing() {
        let machine = machine([.clicked, .pointerExited, .pointerEntered])
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func leavingEarlyCancelsOpening() {
        var machine = machine([.pointerEntered, .pointerExited])
        #expect(machine.deadline == nil)
        machine.handle(.deadlineReached, now: at(1))
        #expect(!machine.isExpanded)
    }

    @Test func repeatedPointerEventsDoNotPushBackTheDeadline() {
        var opening = machine([.pointerEntered])
        opening.handle(.pointerEntered, now: at(0.1))
        #expect(opening.deadline == at(0.15))

        var closing = machine([.clicked, .pointerExited])
        closing.handle(.pointerExited, now: at(0.1))
        #expect(closing.deadline == at(0.35))
    }

    @Test(arguments: [Event.clicked, .fileDragEntered])
    func clickAndFileDragOpenAtOnce(event: Event) {
        let fresh = machine([event])
        #expect(fresh.isExpanded)
        #expect(fresh.deadline == nil)
        let hovering = machine([.pointerEntered, event])
        #expect(hovering.isExpanded)
        #expect(hovering.deadline == nil)
    }

    @Test func clickWhileExpandedDoesNothing() {
        let closing = machine([.clicked, .pointerExited])
        var clicked = closing
        clicked.handle(.clicked, now: at(0.1))
        #expect(clicked == closing)
    }

    @Test func leavingFileDragClosesAfter350Milliseconds() {
        let machine = machine([.fileDragEntered, .fileDragExited])
        #expect(machine.isExpanded)
        #expect(machine.deadline == at(0.35))
    }

    @Test func dragEndingWithThePointerInsideStaysOpen() {
        let machine = machine([.pointerEntered, .fileDragEntered, .fileDragExited])
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func returningFileDragCancelsClosing() {
        let machine = machine([.fileDragEntered, .fileDragExited, .fileDragEntered])
        #expect(machine.deadline == nil)
    }

    @Test(arguments: [
        [Event.clicked],
        [.clicked, .pointerExited],
        [.clicked, .setPinned(true)],
        [.pointerEntered],
    ])
    func escapeClosesAtOnce(events: [Event]) {
        var machine = machine(events)
        machine.handle(.escape, now: start)
        #expect(!machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func afterEscapeHoverNeedsANewEntry() {
        var machine = machine([.clicked, .escape, .pointerEntered])
        #expect(machine.deadline == nil)
        machine.handle(.pointerExited, now: start)
        machine.handle(.pointerEntered, now: start)
        #expect(machine.deadline == at(0.15))
    }

    @Test func pinnedDoesNotCloseOnExit() {
        let machine = machine([.clicked, .setPinned(true), .pointerExited])
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func pinningCancelsAPendingClose() {
        let machine = machine([.clicked, .pointerExited, .setPinned(true)])
        #expect(machine.deadline == nil)
    }

    @Test func pinningDoesNotCancelAPendingOpen() {
        let machine = machine([.pointerEntered, .setPinned(true)])
        #expect(machine.deadline == at(0.15))
    }

    @Test func unpinningOutsideStartsTheClose() {
        var machine = machine([.clicked, .setPinned(true), .pointerExited])
        machine.handle(.setPinned(false), now: at(5))
        #expect(machine.deadline == at(5.35))
    }

    @Test func unpinningInsideStaysOpen() {
        let machine = machine([.clicked, .setPinned(true), .setPinned(false)])
        #expect(machine.deadline == nil)
    }

    @Test func unpinningDuringAFileDragStaysOpen() {
        var machine = machine([.fileDragEntered, .setPinned(true), .setPinned(false)])
        #expect(machine.deadline == nil)
        machine.handle(.pointerExited, now: start)
        #expect(machine.deadline == at(0.35))
    }

    @Test func unpinningAfterAFileDragLeftStartsTheClose() {
        let machine = machine([.fileDragEntered, .setPinned(true), .fileDragExited, .setPinned(false)])
        #expect(machine.deadline == at(0.35))
    }

    @Test func redundantUnpinDoesNotRestartTheClose() {
        var machine = machine([.clicked, .pointerExited])
        machine.handle(.setPinned(false), now: at(0.2))
        #expect(machine.deadline == at(0.35))
    }

    @Test func withoutHoverOnlyClickAndDragOpen() {
        let hovering = machine([.pointerEntered], opensOnHover: false)
        #expect(!hovering.isExpanded)
        #expect(hovering.deadline == nil)
        #expect(machine([.clicked], opensOnHover: false).isExpanded)
        #expect(machine([.fileDragEntered], opensOnHover: false).isExpanded)
    }

    @Test func turningHoverOffCancelsAPendingOpen() {
        var machine = machine([.pointerEntered])
        machine.opensOnHover = false
        #expect(machine.deadline == nil)
    }

    @Test func turningHoverOffKeepsAPendingClose() {
        var machine = machine([.clicked, .pointerExited])
        machine.opensOnHover = false
        #expect(machine.deadline == at(0.35))
    }

    @Test func deadlineReachedWithoutADeadlineDoesNothing() {
        var machine = machine([.clicked])
        machine.handle(.deadlineReached, now: at(10))
        #expect(machine.isExpanded)
    }

    /// VoiceOver opens with `clicked` while the pointer is elsewhere, so no exit will come.
    @Test func openedWithoutThePointerItStaysOpenUntilEscape() {
        var machine = machine([.clicked])
        #expect(machine.deadline == nil)
        machine.handle(.deadlineReached, now: at(60))
        #expect(machine.isExpanded)
        machine.handle(.escape, now: at(60))
        #expect(!machine.isExpanded)
    }

    @Test func openedWithoutThePointerItClosesAfterThePointerEntersAndLeaves() {
        var machine = machine([.clicked, .pointerEntered])
        #expect(machine.deadline == nil)
        machine.handle(.pointerExited, now: at(5))
        #expect(machine.deadline == at(5.35))
        machine.handle(.deadlineReached, now: at(5.35))
        #expect(!machine.isExpanded)
    }

    /// Closing such a surface must also say that the pointer is not there, or the next hover
    /// would be ignored as a repeat of the click's.
    @Test func hoverOpensAgainAfterEscapingWhatThePointerNeverEntered() {
        var machine = machine([.clicked, .escape, .pointerExited])
        #expect(machine.deadline == nil)
        machine.handle(.pointerEntered, now: at(5))
        #expect(machine.deadline == at(5.15))
    }

    // MARK: Typing

    @Test func typingHoldsTheSurfaceOpenWhenThePointerLeaves() {
        var machine = machine([.clicked, .editingBegan, .pointerExited])
        #expect(machine.deadline == nil)
        machine.handle(.deadlineReached, now: at(60))
        #expect(machine.isExpanded)
    }

    @Test func typingCancelsAClosingThatWasPending() {
        let machine = machine([.clicked, .pointerExited, .editingBegan])
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func cancellingAnEditClosesNothing() {
        let machine = machine([.clicked, .editingBegan, .pointerExited, .editingCancelled])
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func theEscapeAfterACancelledEditCloses() {
        let machine = machine([.clicked, .editingBegan, .editingCancelled, .escape])
        #expect(!machine.isExpanded)
    }

    @Test func thePointerLeavingAfterACancelledEditClosesAsUsual() {
        let machine = machine([.clicked, .editingBegan, .editingCancelled, .pointerExited])
        #expect(machine.deadline == at(0.35))
    }

    @Test func losingTheKeyboardWithThePointerOutsideClosesSoon() {
        let machine = machine([.clicked, .editingBegan, .pointerExited, .keyboardLost])
        #expect(machine.deadline == at(0.35))
    }

    @Test func losingTheKeyboardAfterACancelledEditClosesSoonToo() {
        let machine = machine([.clicked, .editingBegan, .pointerExited, .editingCancelled, .keyboardLost])
        #expect(machine.deadline == at(0.35))
    }

    @Test func losingTheKeyboardWithThePointerInsideClosesNothing() {
        let machine = machine([.clicked, .editingBegan, .keyboardLost])
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func losingTheKeyboardKeepsAPinnedSurfaceOpen() {
        let machine = machine([.clicked, .setPinned(true), .editingBegan, .pointerExited, .keyboardLost])
        #expect(machine.deadline == nil)
    }

    @Test func unpinningWhileTypingClosesNothing() {
        let machine = machine([.clicked, .editingBegan, .setPinned(true), .pointerExited, .setPinned(false)])
        #expect(machine.deadline == nil)
    }

    @Test func closingEndsTheHoldOfTyping() {
        let machine = machine([.clicked, .editingBegan, .escape, .pointerExited, .clicked, .pointerExited])
        #expect(machine.deadline == at(0.35))
    }

    @Test func keyboardEventsOfAClosedSurfaceDoNothing() {
        var machine = machine([.keyboardLost, .editingCancelled])
        #expect(!machine.isExpanded)
        #expect(machine.deadline == nil)
        machine.handle(.editingBegan, now: start)
        #expect(!machine.isExpanded)
        #expect(machine.deadline == nil)
    }
}
