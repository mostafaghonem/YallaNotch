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

    @Test func staysSilentWhenASuspendedQueueResumesTheSameAlert() {
        var announcer = AlertAnnouncer()
        var queue = AlertQueue()
        var spoken: [String?] = []
        queue.enqueue(alert(.charging, "Charging"), now: now)
        spoken.append(announcer.announcement(for: queue.current))
        queue.setSuspended(true, now: now)
        spoken.append(announcer.announcement(for: queue.current))
        queue.setSuspended(false, now: now)
        spoken.append(announcer.announcement(for: queue.current))
        #expect(spoken == ["Charging", nil, nil])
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
