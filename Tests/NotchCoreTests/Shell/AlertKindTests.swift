import Foundation
import Testing
@testable import NotchCore

/// How long each kind shows and may wait, and the queue's handling of the kinds that differ.
struct AlertKindTests {
    let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    private func alert(
        _ kind: AlertKind, _ message: String = "", created: TimeInterval = 0, tab: ModuleID? = nil
    ) -> NotchAlert {
        NotchAlert(
            kind: kind, symbol: "bolt", message: message, trailing: nil,
            tint: .neutral, createdAt: at(created), tab: tab)
    }

    /// Lets every alert run out and notes each one's message and when it came on.
    private func drain(_ queue: inout AlertQueue, from: TimeInterval) -> [String] {
        var shown: [String] = []
        var since = from
        while let current = queue.current, let deadline = queue.deadline {
            shown.append("\(current.message)@\(Int(since))")
            since = deadline.timeIntervalSince(start)
            queue.deadlineReached(now: deadline)
        }
        return shown
    }

    @Test(arguments: [
        (AlertKind.charging, 5.0, 10.0), (.lowBattery, 3, 10), (.timerFinished, 3, 10),
        (.taskStarted, 8, 120), (.prayerTime, 10, 600),
        (.airDropSent, 3, 10), (.linkCleaned, 5, 5),
    ])
    func eachKindHasItsTimes(kind: AlertKind, duration: TimeInterval, wait: TimeInterval) {
        #expect(kind.duration == duration)
        #expect(kind.longestWait == wait)

        var queue = AlertQueue()
        queue.enqueue(alert(kind), now: start)
        #expect(queue.deadline == at(duration))
    }

    @Test(arguments: AlertKind.allCases)
    func aKindMayWaitExactlyItsLongestWaitFromCreation(kind: AlertKind) {
        for (age, shown) in [(kind.longestWait, true), (kind.longestWait + 0.001, false)] {
            var queue = AlertQueue()
            queue.setSuspended(true, now: start)
            queue.enqueue(alert(kind), now: start)
            queue.setSuspended(false, now: at(age))
            #expect((queue.current != nil) == shown)
        }
    }

    @Test func anAlertThatArrivesTooOldIsDroppedEvenOverOneOfItsKind() {
        var queue = AlertQueue()
        queue.enqueue(alert(.airDropSent, "now", created: 100), now: at(100))
        queue.enqueue(alert(.airDropSent, "old", created: 0), now: at(101))
        #expect(queue.current?.message == "now")
        #expect(queue.deadline == at(103))
    }

    @Test(arguments: [(AlertKind.taskStarted, false), (.prayerTime, true)])
    func threeMinutesOfOpenPanelDropsATaskButNotAPrayer(kind: AlertKind, shown: Bool) {
        var queue = AlertQueue()
        queue.setSuspended(true, now: start)
        queue.enqueue(alert(kind), now: start)
        queue.setSuspended(false, now: at(180))
        #expect((queue.current != nil) == shown)
    }

    @Test func threeTasksOfTheSameMinuteFollowABatteryAlertInOrder() {
        var queue = AlertQueue()
        queue.enqueue(alert(.lowBattery, "battery"), now: start)
        for title in ["first", "second", "third"] {
            queue.enqueue(alert(.taskStarted, title, created: 1), now: at(1))
        }
        #expect(drain(&queue, from: 0) == ["battery@0", "first@3", "second@11", "third@19"])
    }

    @Test func aTaskWaitsBehindTheTaskOnScreenInsteadOfReplacingIt() {
        var queue = AlertQueue()
        queue.enqueue(alert(.taskStarted, "first"), now: start)
        queue.enqueue(alert(.taskStarted, "second", created: 2), now: at(2))
        #expect(queue.current?.message == "first")
        #expect(queue.deadline == at(8))
        #expect(drain(&queue, from: 0) == ["first@0", "second@8"])
    }

    @Test func aSecondPrayerStillReplacesTheOneOnScreen() {
        var queue = AlertQueue()
        queue.enqueue(alert(.prayerTime, "old"), now: start)
        queue.enqueue(alert(.prayerTime, "new", created: 2), now: at(2))
        #expect(queue.current?.message == "new")
        #expect(queue.deadline == at(12))
    }

    @Test(arguments: AlertKind.allCases)
    func anInterruptedAlertReturnsFiveSecondsLaterForItsWholeTime(kind: AlertKind) {
        var queue = AlertQueue()
        queue.enqueue(alert(kind), now: start)
        queue.setSuspended(true, now: start)
        queue.setSuspended(false, now: at(5))
        #expect(queue.current?.kind == kind)
        #expect(queue.deadline == at(5 + kind.duration))
    }

    @Test(arguments: AlertKind.allCases)
    func anInterruptedAlertDoesNotReturnThirtySecondsLater(kind: AlertKind) {
        var queue = AlertQueue()
        queue.enqueue(alert(kind), now: start)
        queue.setSuspended(true, now: at(1))
        queue.setSuspended(false, now: at(31))
        #expect(queue.current == nil)
        #expect(queue.deadline == nil)
    }

    @Test(arguments: [(10.0, true), (10.001, false)])
    func anInterruptedAlertHasTenSecondsFromCreation(age: TimeInterval, returns: Bool) {
        var queue = AlertQueue()
        queue.enqueue(alert(.prayerTime), now: start)
        queue.setSuspended(true, now: at(1))
        queue.setSuspended(false, now: at(age))
        #expect((queue.current != nil) == returns)
    }

    /// The ten seconds count from creation, not from when it came on.
    @Test func aTaskThatWaitedThenWasInterruptedIsDroppedWhileAWaitingOneStays() {
        var queue = AlertQueue()
        queue.setSuspended(true, now: start)
        queue.enqueue(alert(.taskStarted, "shown"), now: start)
        queue.enqueue(alert(.taskStarted, "waiting"), now: start)
        queue.setSuspended(false, now: at(60))
        #expect(queue.current?.message == "shown")
        queue.setSuspended(true, now: at(61))
        queue.setSuspended(false, now: at(62))
        #expect(queue.current?.message == "waiting")
    }

    @Test func aNewAlertThatReplacesAnInterruptedOneWaitsItsOwnTime() {
        var queue = AlertQueue()
        queue.enqueue(alert(.prayerTime, "old"), now: start)
        queue.setSuspended(true, now: at(1))
        queue.enqueue(alert(.prayerTime, "new", created: 5), now: at(5))
        queue.setSuspended(false, now: at(100))
        #expect(queue.current?.message == "new")
    }

    @Test func dismissingTheAlertOnScreenShowsTheNext() {
        var queue = AlertQueue()
        let first = alert(.prayerTime, "first")
        queue.enqueue(first, now: start)
        queue.enqueue(alert(.airDropSent, "second"), now: start)
        queue.dismiss(first.id, now: at(2))
        #expect(queue.current?.message == "second")
        #expect(queue.deadline == at(5))
    }

    /// Whoever handled a click may have posted an alert that took its place.
    @Test func dismissingAnAlertThatIsNoLongerOnScreenChangesNothing() {
        var queue = AlertQueue()
        let first = alert(.prayerTime, "first")
        queue.enqueue(first, now: start)
        queue.enqueue(alert(.prayerTime, "second"), now: start)
        let before = queue
        queue.dismiss(first.id, now: at(1))
        #expect(queue == before)
    }

    @Test func droppingTheKindOnScreenShowsTheNextAndForgetsTheWaitingOnesOfThatKind() {
        var queue = AlertQueue()
        queue.enqueue(alert(.taskStarted, "first"), now: start)
        queue.enqueue(alert(.taskStarted, "second"), now: start)
        queue.enqueue(alert(.airDropSent, "battery"), now: start)
        queue.drop([.taskStarted], now: at(2))
        #expect(queue.current?.message == "battery")
        #expect(queue.deadline == at(5))
        #expect(drain(&queue, from: 2) == ["battery@2"])
    }

    @Test func droppingAWaitingKindLeavesTheOneOnScreenAndItsDeadline() {
        var queue = AlertQueue()
        queue.enqueue(alert(.airDropSent, "battery"), now: start)
        queue.enqueue(alert(.prayerTime, "prayer"), now: start)
        queue.drop([.prayerTime], now: at(1))
        #expect(queue.deadline == at(3))
        #expect(drain(&queue, from: 0) == ["battery@0"])
    }

    @Test func droppingSkipsStaleAlertsForTheNextFreshOne() {
        var queue = AlertQueue()
        queue.enqueue(alert(.prayerTime, "prayer"), now: start)
        queue.enqueue(alert(.airDropSent, "old"), now: start)
        queue.enqueue(alert(.taskStarted, "task"), now: start)
        queue.drop([.prayerTime], now: at(11))
        #expect(queue.current?.message == "task")
    }

    @Test func anAlertSetAsideByTheOpenPanelIsDroppedToo() {
        var queue = AlertQueue()
        queue.enqueue(alert(.prayerTime, "prayer"), now: start)
        queue.setSuspended(true, now: at(1))
        queue.drop([.prayerTime], now: at(2))
        #expect(queue.current == nil)
        queue.setSuspended(false, now: at(3))
        #expect(queue.current == nil)
    }

    @Test func droppingNothingChangesNothing() {
        var queue = AlertQueue()
        queue.enqueue(alert(.airDropSent), now: start)
        let before = queue
        queue.drop([], now: at(100))
        #expect(queue == before)
    }

    @Test func anAlertCarriesNoTabAndTakesNoClickUnlessItSays() {
        let plain = NotchAlert(
            kind: .charging, symbol: "bolt", message: "", trailing: nil, tint: .neutral, createdAt: start)
        #expect(plain.tab == nil)
        #expect(!plain.handlesClick)
        #expect(alert(.taskStarted, tab: .tasks).tab == .tasks)
    }
}
