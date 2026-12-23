import Foundation
import Testing
@testable import NotchCore

struct SaveDelayTests {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    @Test func nothingWaitsAtFirst() {
        #expect(SaveDelay().deadline == nil)
    }

    @Test func savesHalfASecondAfterTheLastChange() {
        var delay = SaveDelay()
        delay.typed(now: t0)
        #expect(delay.deadline == t0.addingTimeInterval(0.5))
        delay.typed(now: t0.addingTimeInterval(0.4))
        #expect(delay.deadline == t0.addingTimeInterval(0.9))
    }

    @Test func nothingWaitsOnceSaved() {
        var delay = SaveDelay()
        delay.typed(now: t0)
        delay.saved()
        #expect(delay.deadline == nil)
    }
}
