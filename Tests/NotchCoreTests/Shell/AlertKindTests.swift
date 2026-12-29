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
        (.airDropSent, 3, 10), (.linkCleaned, 5, 5), (.aiMessage, 5, 10),
    ])
    func eachKindHasItsTimes(kind: AlertKind, duration: TimeInterval, wait: TimeInterval) {
        #expect(kind.duration == duration)
        #expect(kind.longestWait == wait)

        var queue = AlertQueue()
        queue.enqueue(alert(kind), now: start)
        #expect(queue.deadline == at(duration))
    }

    @Test func aiAlertRespectsThePanelAndSwitch() throws {
        let a = try MCPAlert.make(text: "اكتمل البناء", now: start, enabled: true)
        #expect(a.kind == .aiMessage && !a.takesClickInOpenPanel && a.tab == nil)
        #expect(throws: MCPFailure.alertsOff) { try MCPAlert.make(text: "Done", now: start, enabled: false) }
        var q = AlertQueue()
        q.enqueue(alert(.prayerTime), now: start)
        q.enqueue(a, now: start)
        #expect(q.drop([.aiMessage], now: start) == [.aiMessage])
        #expect(q.current?.kind == .prayerTime)
    }

    @Test(arguments: AlertKind.allCases)
    func aKindMayWaitExactlyItsLongestWaitFromCreation(kind: AlertKind) {
        for (age, shown) in [(kind.longestWait, true), (kind.longestWait + 0.001, false)] {
            var queue = AlertQueue()
            // Another kind than the one tried, so that it waits rather than replaces.
            let blocker = alert(kind == .charging ? .airDropSent : .charging, "blocker")
            queue.enqueue(blocker, now: start)
            queue.enqueue(alert(kind), now: start)
            queue.dismiss(blocker.id, now: at(age))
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
    func threeMinutesBehindAnotherAlertDropsATaskButNotAPrayer(kind: AlertKind, shown: Bool) {
        var queue = AlertQueue()
        let blocker = alert(.charging)
        queue.enqueue(blocker, now: start)
        queue.enqueue(alert(kind), now: start)
        queue.dismiss(blocker.id, now: at(180))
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
    func nothingInterruptsAnAlertBeforeItsOwnTimeIsUp(kind: AlertKind) {
        var queue = AlertQueue()
        let first = alert(kind)
        queue.enqueue(first, now: start)
        queue.deadlineReached(now: at(kind.duration - 0.001))
        #expect(queue.current == first)
        #expect(queue.deadline == at(kind.duration))
        queue.deadlineReached(now: at(kind.duration))
        #expect(queue.current == nil)
    }

    /// However long it waited, once on screen it has its whole time.
    @Test(arguments: [AlertKind.taskStarted, .prayerTime])
    func anAlertThatWaitedLongStillShowsForItsWholeTime(kind: AlertKind) {
        var queue = AlertQueue()
        let blocker = alert(.charging)
        queue.enqueue(blocker, now: start)
        queue.enqueue(alert(kind), now: start)
        queue.dismiss(blocker.id, now: at(60))
        #expect(queue.current?.kind == kind)
        #expect(queue.deadline == at(60 + kind.duration))
    }

    @Test func tasksThatWaitedAMinuteStillShowInOrder() {
        var queue = AlertQueue()
        let blocker = alert(.charging, "blocker")
        queue.enqueue(blocker, now: start)
        queue.enqueue(alert(.taskStarted, "first"), now: start)
        queue.enqueue(alert(.taskStarted, "second"), now: start)
        queue.dismiss(blocker.id, now: at(60))
        #expect(drain(&queue, from: 60) == ["first@60", "second@68"])
    }

    @Test func aNewerAlertThatReplacesAWaitingOneWaitsItsOwnTime() {
        var queue = AlertQueue()
        let blocker = alert(.charging)
        queue.enqueue(blocker, now: start)
        queue.enqueue(alert(.prayerTime, "old"), now: start)
        queue.enqueue(alert(.prayerTime, "new", created: 100), now: at(100))
        queue.dismiss(blocker.id, now: at(650))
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

    /// Only what was really there is reported, for the log.
    @Test func droppingReportsTheAlertsItRemoved() {
        var queue = AlertQueue()
        queue.enqueue(alert(.prayerTime), now: start)
        queue.enqueue(alert(.taskStarted), now: start)
        queue.enqueue(alert(.airDropSent), now: start)
        #expect(queue.drop([.prayerTime, .taskStarted, .charging], now: at(1)) == [.prayerTime, .taskStarted])
        #expect(queue.drop([.prayerTime], now: at(1)) == [])
        #expect(queue.current?.kind == .airDropSent)
        #expect(queue.takeStale() == [])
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
