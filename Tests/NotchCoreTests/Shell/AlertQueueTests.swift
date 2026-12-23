import Foundation
import Testing
@testable import NotchCore

struct AlertQueueTests {
    let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    private func alert(_ kind: AlertKind, _ message: String = "", created: TimeInterval = 0) -> NotchAlert {
        NotchAlert(
            kind: kind, symbol: "bolt", message: message, trailing: nil,
            tint: .neutral, createdAt: at(created))
    }

    private func queue(_ alerts: [NotchAlert]) -> AlertQueue {
        var queue = AlertQueue()
        for alert in alerts { queue.enqueue(alert, now: start) }
        return queue
    }

    @Test func showsAnAlertForThreeSeconds() {
        let first = alert(.airDropSent)
        var queue = queue([first])
        #expect(queue.current == first)
        #expect(queue.deadline == at(3))
        queue.deadlineReached(now: at(2.999))
        #expect(queue.current == first)
        #expect(queue.deadline == at(3))
        queue.deadlineReached(now: at(3))
        #expect(queue.current == nil)
        #expect(queue.deadline == nil)
    }

    @Test func showsAlertsFirstInFirstOut() {
        var queue = queue([alert(.airDropSent), alert(.lowBattery), alert(.timerFinished)])
        #expect(queue.current?.kind == .airDropSent)
        queue.deadlineReached(now: at(3))
        #expect(queue.current?.kind == .lowBattery)
        #expect(queue.deadline == at(6))
        queue.deadlineReached(now: at(6))
        #expect(queue.current?.kind == .timerFinished)
    }

    @Test func sameKindAsCurrentReplacesItAndRestartsTheTime() {
        var queue = queue([alert(.airDropSent, "old")])
        queue.enqueue(alert(.airDropSent, "new"), now: at(2))
        #expect(queue.current?.message == "new")
        #expect(queue.deadline == at(5))
        queue.deadlineReached(now: at(5))
        #expect(queue.current == nil)
    }

    @Test func sameKindWaitingIsReplacedInPlace() {
        var queue = queue([alert(.airDropSent), alert(.lowBattery, "old"), alert(.timerFinished)])
        queue.enqueue(alert(.lowBattery, "new"), now: at(1))
        queue.deadlineReached(now: at(3))
        #expect(queue.current?.message == "new")
        queue.deadlineReached(now: at(6))
        #expect(queue.current?.kind == .timerFinished)
    }

    @Test func suspendingHidesCurrentAndResumingShowsItFirstForAFreshThreeSeconds() {
        var queue = queue([alert(.airDropSent), alert(.lowBattery)])
        queue.setSuspended(true, now: at(1))
        #expect(queue.current == nil)
        #expect(queue.deadline == nil)
        queue.setSuspended(false, now: at(4))
        #expect(queue.current?.kind == .airDropSent)
        #expect(queue.deadline == at(7))
        queue.deadlineReached(now: at(7))
        #expect(queue.current?.kind == .lowBattery)
    }

    @Test func nothingShowsWhileSuspended() {
        var queue = AlertQueue()
        queue.setSuspended(true, now: start)
        queue.enqueue(alert(.airDropSent, "old"), now: start)
        queue.enqueue(alert(.airDropSent, "new"), now: start)
        queue.deadlineReached(now: at(5))
        #expect(queue.current == nil)
        #expect(queue.deadline == nil)
        queue.setSuspended(false, now: at(5))
        #expect(queue.current?.message == "new")
        queue.deadlineReached(now: at(8))
        #expect(queue.current == nil)
    }

    @Test func repeatedSuspensionCallsChangeNothing() {
        var showing = queue([alert(.airDropSent)])
        showing.setSuspended(false, now: at(1))
        #expect(showing.deadline == at(3))

        showing.setSuspended(true, now: at(1))
        let suspended = showing
        showing.setSuspended(true, now: at(2))
        #expect(showing == suspended)
    }

    @Test(arguments: [(TimeInterval(10), true), (10.001, false)])
    func alertsOlderThanTenSecondsAreDroppedAtTheirTurn(age: TimeInterval, shown: Bool) {
        var queue = AlertQueue()
        queue.setSuspended(true, now: start)
        queue.enqueue(alert(.airDropSent), now: start)
        queue.setSuspended(false, now: at(age))
        #expect((queue.current != nil) == shown)
        #expect((queue.deadline != nil) == shown)
    }

    @Test func staleAlertsAreSkippedForTheNextFreshOne() {
        var queue = queue([alert(.airDropSent), alert(.lowBattery), alert(.timerFinished, created: 8)])
        queue.deadlineReached(now: at(11))
        #expect(queue.current?.kind == .timerFinished)
        #expect(queue.deadline == at(14))
    }

    @Test func deadlineReachedWithoutAnAlertDoesNothing() {
        var queue = AlertQueue()
        queue.deadlineReached(now: start)
        #expect(queue == AlertQueue())
    }

    @Test func withdrawingAWaitingAlertLeavesTheOneShowing() {
        let gone = alert(.taskStarted, "gone")
        let shown = alert(.airDropSent)
        var queue = queue([shown, gone, alert(.taskStarted, "stays")])
        queue.withdraw(gone.id, now: at(1))
        #expect(queue.current == shown)
        #expect(queue.deadline == at(3))
        queue.deadlineReached(now: at(3))
        #expect(queue.current?.message == "stays")
    }

    @Test func withdrawingTheAlertOnScreenBringsOnTheNext() {
        let gone = alert(.taskStarted, "gone")
        var queue = queue([gone, alert(.airDropSent)])
        queue.withdraw(gone.id, now: at(1))
        #expect(queue.current?.kind == .airDropSent)
        #expect(queue.deadline == at(4))
    }

    @Test func withdrawingAnAlertSetAsideByTheOpenPanelKeepsItAway() {
        let gone = alert(.taskStarted, "gone")
        var queue = queue([gone])
        queue.setSuspended(true, now: at(1))
        queue.withdraw(gone.id, now: at(2))
        queue.setSuspended(false, now: at(3))
        #expect(queue.current == nil)
        #expect(queue.deadline == nil)
    }

    @Test func withdrawingWhileSuspendedShowsNothing() {
        let gone = alert(.taskStarted, "gone")
        var queue = AlertQueue()
        queue.setSuspended(true, now: start)
        queue.enqueue(gone, now: start)
        queue.enqueue(alert(.airDropSent), now: start)
        queue.withdraw(gone.id, now: at(1))
        #expect(queue.current == nil)
        queue.setSuspended(false, now: at(2))
        #expect(queue.current?.kind == .airDropSent)
    }

    @Test func withdrawingAnUnknownAlertChangesNothing() {
        var queue = queue([alert(.airDropSent), alert(.lowBattery)])
        let before = queue
        queue.withdraw(UUID(), now: at(1))
        #expect(queue == before)
    }

    // MARK: - Changing an alert in place

    private func changed(_ old: NotchAlert, _ message: String) -> NotchAlert {
        NotchAlert(
            id: old.id, kind: old.kind, symbol: old.symbol, message: message, trailing: nil,
            tint: old.tint, createdAt: old.createdAt)
    }

    @Test func updatingTheAlertOnScreenKeepsItsTime() {
        let first = alert(.airDropSent, "old")
        var queue = queue([first])
        queue.update(changed(first, "new"))
        #expect(queue.current?.message == "new")
        #expect(queue.current?.id == first.id)
        #expect(queue.deadline == at(3))
    }

    @Test func updatingAWaitingAlertChangesItInItsPlace() {
        let second = alert(.airDropSent, "old")
        var queue = queue([alert(.lowBattery), second, alert(.timerFinished)])
        queue.update(changed(second, "new"))
        queue.deadlineReached(now: at(3))
        #expect(queue.current?.message == "new")
    }

    @Test func updatingAnAlertThatHasGoneShowsNothing() {
        let first = alert(.airDropSent, "old")
        var queue = queue([first])
        queue.deadlineReached(now: at(3))
        queue.update(changed(first, "new"))
        #expect(queue.current == nil)
        #expect(queue.deadline == nil)
    }
}
