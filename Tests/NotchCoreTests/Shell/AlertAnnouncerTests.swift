import Foundation
import Testing

@testable import NotchCore

struct AlertAnnouncerTests {
    private let now = Date(timeIntervalSinceReferenceDate: 1000)

    private func alert(_ kind: AlertKind, _ message: String, trailing: String? = nil) -> NotchAlert {
        NotchAlert(kind: kind, symbol: "bolt.fill", message: message, trailing: trailing, tint: .neutral, createdAt: now)
    }

    @Test func announcesTheMessageThenTheValueOnce() {
        var announcer = AlertAnnouncer()
        let charging = alert(.charging, "Charging", trailing: "80%")
        let spoken = [announcer.announcement(for: charging), announcer.announcement(for: charging)]
        #expect(spoken == ["Charging, 80%", nil])
    }

    /// The coordinator asks after every change, such as the panel opening or closing over it.
    @Test func saysAnAlertOnceWhenItComesOnHoweverOftenItIsAsked() {
        var announcer = AlertAnnouncer()
        var queue = AlertQueue()
        var spoken: [String?] = []
        queue.enqueue(alert(.charging, "Charging"), now: now)
        queue.enqueue(alert(.airDropSent, "Sent"), now: now)
        for _ in 0..<3 { spoken.append(announcer.announcement(for: queue.current)) }
        queue.deadlineReached(now: now.addingTimeInterval(AlertKind.charging.duration))
        for _ in 0..<2 { spoken.append(announcer.announcement(for: queue.current)) }
        #expect(spoken == ["Charging", nil, nil, "Sent", nil])
    }

    @Test func announcesEachNewAlertIncludingAReplacementOfItsKind() {
        var announcer = AlertAnnouncer()
        let spoken = [
            announcer.announcement(for: alert(.lowBattery, "20 left")),
            announcer.announcement(for: alert(.lowBattery, "10 left")),
            announcer.announcement(for: nil),
            announcer.announcement(for: alert(.timerFinished, "Done")),
        ]
        #expect(spoken == ["20 left", "10 left", nil, "Done"])
    }
}
