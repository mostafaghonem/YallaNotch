import Foundation
import Testing

@testable import NotchCore

struct KeepAwakeTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func startsOffAndUntilTurnedOff() {
        let keepAwake = KeepAwake()
        #expect(!keepAwake.isOn)
        #expect(keepAwake.choice == .untilOff)
        #expect(keepAwake.end == nil)
    }

    @Test func theChoicesHaveTheirLengths() {
        #expect(KeepAwake.Choice.allCases.map(\.duration) == [1800, 3600, 7200, nil])
    }

    @Test func aClickTurnsOnWithTheLastChoiceAndASecondOff() {
        var keepAwake = KeepAwake(choice: .hour)
        keepAwake.toggle(now: start)
        #expect(keepAwake.isOn)
        #expect(keepAwake.end == start + 3600)
        keepAwake.toggle(now: start + 60)
        #expect(!keepAwake.isOn)
        #expect(keepAwake.choice == .hour)
    }

    @Test func choosingTurnsOnAndIsRemembered() {
        var keepAwake = KeepAwake()
        keepAwake.choose(.halfHour, now: start)
        #expect(keepAwake.isOn)
        #expect(keepAwake.choice == .halfHour)
        #expect(keepAwake.timeLeft(now: start + 600) == 1200)
    }

    @Test func untilTurnedOffHasNoEnd() {
        var keepAwake = KeepAwake()
        keepAwake.toggle(now: start)
        #expect(keepAwake.isOn)
        #expect(keepAwake.timeLeft(now: start + 999_999) == nil)
        let ended1 = keepAwake.expire(now: start + 999_999)
        #expect(!ended1)
        #expect(keepAwake.isOn)
    }

    @Test func endsAtTheEndDateEvenAfterALongSleep() {
        var keepAwake = KeepAwake()
        keepAwake.choose(.twoHours, now: start)
        let ended2 = keepAwake.expire(now: start + 7199)
        #expect(!ended2)
        let ended3 = keepAwake.expire(now: start + 90_000)
        #expect(ended3)
        #expect(!keepAwake.isOn)
        let ended4 = keepAwake.expire(now: start + 90_001)
        #expect(!ended4)
    }

    @Test func whatIsLeftIsNeverNegative() {
        var keepAwake = KeepAwake()
        keepAwake.choose(.halfHour, now: start)
        #expect(keepAwake.timeLeft(now: start + 5000) == 0)
    }

    /// A clock set back gives more time, up to what the end date says; nothing special happens.
    @Test func aClockSetBackKeepsTheEndDate() {
        var keepAwake = KeepAwake()
        keepAwake.choose(.halfHour, now: start)
        let ended5 = keepAwake.expire(now: start - 3600)
        #expect(!ended5)
        #expect(keepAwake.end == start + 1800)
    }
}
