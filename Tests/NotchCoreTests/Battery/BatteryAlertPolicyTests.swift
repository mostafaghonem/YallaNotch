import Foundation
import Testing

@testable import NotchCore

struct BatteryAlertPolicyTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func unplugged(_ percent: Int) -> BatteryState {
        BatteryState(percent: percent, isPluggedIn: false, isCharging: false, isCharged: false)
    }

    private func plugged(_ percent: Int) -> BatteryState {
        BatteryState(percent: percent, isPluggedIn: true, isCharging: true, isCharged: false)
    }

    /// The alerts of each reading in turn, `step` seconds apart. A nil reading is a failed one.
    private func run(_ readings: [BatteryState?], step: TimeInterval = 60) -> [[BatteryAlert]] {
        var policy = BatteryAlertPolicy()
        var old: BatteryState?
        return readings.enumerated().map { index, new in
            defer { old = new }
            guard let new else { return [] }
            return policy.alerts(from: old, to: new, now: start + step * Double(index))
        }
    }

    @Test func pluggingInAlertsOnce() {
        #expect(run([unplugged(50), plugged(50), plugged(51)]) == [[], [.pluggedIn(isCharging: true)], []])
    }

    @Test func crossingEachThresholdAlertsOnce() {
        #expect(
            run([unplugged(21), unplugged(20), unplugged(19), unplugged(11), unplugged(10), unplugged(9)])
                == [[], [.lowBattery(threshold: 20)], [], [], [.lowBattery(threshold: 10)], []])
    }

    @Test func aWobbleAroundAThresholdAlertsOnce() {
        #expect(
            run([unplugged(21), unplugged(20), unplugged(21), unplugged(20)])
                == [[], [.lowBattery(threshold: 20)], [], []])
    }

    @Test func aJumpOverBothThresholdsAlertsOnlyTheLowest() {
        #expect(
            run([unplugged(25), unplugged(8), unplugged(15), unplugged(8)])
                == [[], [.lowBattery(threshold: 10)], [], []])
    }

    @Test func pluggingInReArms() {
        #expect(
            run([unplugged(21), unplugged(20), plugged(20), plugged(30), unplugged(30), unplugged(20)])
                == [[], [.lowBattery(threshold: 20)], [.pluggedIn(isCharging: true)], [], [], [.lowBattery(threshold: 20)]])
    }

    @Test func aFirstReadingAboveTenIsSilentAndStaysSilentForTheThresholdsPassed() {
        #expect(run([unplugged(15), unplugged(21), unplugged(20)]) == [[], [], []])
        #expect(run([unplugged(20), unplugged(19)]) == [[], []])
        #expect(run([unplugged(15), unplugged(10)]) == [[], [.lowBattery(threshold: 10)]])
    }

    @Test func aFirstReadingAtTenOrLessAlerts() {
        #expect(run([unplugged(10)]) == [[.lowBattery(threshold: 10)]])
        #expect(run([unplugged(3), unplugged(2)]) == [[.lowBattery(threshold: 10)], []])
    }

    @Test func aFirstReadingWhilePluggedInIsSilent() {
        #expect(run([plugged(5)]) == [[]])
    }

    @Test func unpluggingBetweenElevenAndTwentyIsSilent() {
        #expect(run([plugged(15), unplugged(15), unplugged(14)]) == [[], [], []])
        #expect(run([plugged(20), unplugged(20)]) == [[], []])
        #expect(run([plugged(11), unplugged(11)]) == [[], []])
    }

    @Test func unpluggingAtTenOrLessAlertsOncePerDischarge() {
        #expect(run([plugged(10), unplugged(10), unplugged(9)]) == [[], [.lowBattery(threshold: 10)], []])
        #expect(
            run([plugged(8), unplugged(8), plugged(8), unplugged(8)])
                == [[], [.lowBattery(threshold: 10)], [.pluggedIn(isCharging: true)], [.lowBattery(threshold: 10)]])
    }

    @Test func aLooseCableRepeatsTheVeryLowAlertAtMostOnceInTenSeconds() {
        // Two seconds apart: unplugged at 2, 6, 10 and 14.
        let readings = (0..<8).map { $0.isMultiple(of: 2) ? plugged(8) : unplugged(8) }
        #expect(
            run(readings, step: 2)
                == [[], [.lowBattery(threshold: 10)], [.pluggedIn(isCharging: true)], [], [], [], [], [.lowBattery(threshold: 10)]])
        // Launching low counts as the first of them.
        #expect(
            run([unplugged(8), plugged(8), unplugged(8)], step: 2)
                == [[.lowBattery(threshold: 10)], [.pluggedIn(isCharging: true)], []])
    }

    @Test func aFailedReadingDoesNotRepeatAnAlert() {
        #expect(run([unplugged(8), nil, unplugged(8)]) == [[.lowBattery(threshold: 10)], [], []])
    }

    @Test func aLooseCableAlertsAtMostOnceInTenSeconds() {
        // Two seconds apart: plugged in at 2, 6, 10 and 14.
        let readings = (0..<8).map { $0.isMultiple(of: 2) ? unplugged(50) : plugged(50) }
        #expect(
            run(readings, step: 2)
                == [[], [.pluggedIn(isCharging: true)], [], [], [], [], [], [.pluggedIn(isCharging: true)]])
    }

    @Test func aPlugTooSoonToAlertStillReArms() {
        #expect(
            run([unplugged(50), plugged(50), unplugged(20), plugged(20), unplugged(21), unplugged(20)], step: 1)
                == [[], [.pluggedIn(isCharging: true)], [.lowBattery(threshold: 20)], [], [], [.lowBattery(threshold: 20)]])
    }

    // MARK: - Charging that starts after the plug

    private func waiting(_ percent: Int) -> BatteryState {
        BatteryState(percent: percent, isPluggedIn: true, isCharging: false, isCharged: false)
    }

    @Test func pluggingInWithoutChargingSaysSo() {
        #expect(run([unplugged(50), waiting(50)]) == [[], [.pluggedIn(isCharging: false)]])
    }

    @Test(arguments: [1.0, 5])
    func chargingThatStartsWithinFiveSecondsChangesTheAlertOnce(step: TimeInterval) {
        #expect(
            run([unplugged(50), waiting(50), plugged(50), waiting(50), plugged(50)], step: step)
                == [[], [.pluggedIn(isCharging: false)], [.chargingStarted], [], []])
    }

    @Test func chargingThatStartsLaterIsSilent() {
        #expect(
            run([unplugged(50), waiting(50), plugged(50)], step: 5.5)
                == [[], [.pluggedIn(isCharging: false)], []])
    }

    @Test func chargingAlreadyAtThePlugIsNotSaidTwice() {
        #expect(run([unplugged(50), plugged(50), plugged(51)], step: 1) == [[], [.pluggedIn(isCharging: true)], []])
    }

    @Test func unpluggingForgetsTheWait() {
        // The second plug is too soon to alert, so there is nothing for its charging to change.
        #expect(
            run([unplugged(50), waiting(50), unplugged(50), waiting(50), plugged(50)], step: 1)
                == [[], [.pluggedIn(isCharging: false)], [], [], []])
    }

    @Test func aFirstReadingPluggedInNeverSaysCharging() {
        #expect(run([waiting(50), plugged(50)], step: 1) == [[], []])
    }

    @Test func aFailedReadingKeepsTheWait() {
        #expect(
            run([unplugged(50), waiting(50), nil, plugged(50)], step: 1)
                == [[], [.pluggedIn(isCharging: false)], [], [.chargingStarted]])
    }
}
