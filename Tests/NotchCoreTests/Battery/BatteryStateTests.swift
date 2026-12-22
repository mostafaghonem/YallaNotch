import IOKit.ps
import Testing

@testable import NotchCore

struct BatteryStateTests {
    private func description(
        type: String = kIOPSInternalBatteryType, current: Int = 64, max: Int = 100,
        source: String = kIOPSBatteryPowerValue, charging: Bool = false, charged: Bool? = nil
    ) -> [String: Any] {
        var description: [String: Any] = [
            kIOPSTypeKey: type, kIOPSCurrentCapacityKey: current, kIOPSMaxCapacityKey: max,
            kIOPSPowerSourceStateKey: source, kIOPSIsChargingKey: charging, kIOPSIsPresentKey: true,
        ]
        description[kIOPSIsChargedKey] = charged
        return description
    }

    private func state(_ percent: Int, plugged: Bool = false, charging: Bool = false, charged: Bool = false)
        -> BatteryState
    {
        BatteryState(percent: percent, isPluggedIn: plugged, isCharging: charging, isCharged: charged)
    }

    @Test func readsADischargingBattery() {
        #expect(BatteryState(powerSources: [description()]) == state(64))
    }

    @Test func readsChargingAndCharged() {
        #expect(
            BatteryState(powerSources: [description(source: kIOPSACPowerValue, charging: true)])
                == state(64, plugged: true, charging: true))
        #expect(
            BatteryState(powerSources: [description(current: 100, source: kIOPSACPowerValue, charged: true)])
                == state(100, plugged: true, charged: true))
    }

    /// Optimised charging holds the level with the cable in.
    @Test func pluggedInAndNotChargingIsPluggedIn() {
        #expect(
            BatteryState(powerSources: [description(current: 80, source: kIOPSACPowerValue)])
                == state(80, plugged: true))
    }

    @Test func scalesByTheMaximumCapacity() {
        #expect(BatteryState(powerSources: [description(current: 2600, max: 5200)])?.percent == 50)
        #expect(BatteryState(powerSources: [description(current: 2, max: 3)])?.percent == 67)
        #expect(BatteryState(powerSources: [description(current: 105)])?.percent == 100)
        #expect(BatteryState(powerSources: [description(current: -1)])?.percent == 0)
    }

    @Test func takesOnlyTheInternalBattery() {
        let ups = description(type: kIOPSUPSType, current: 90)
        let mouse = description(type: "Mouse", current: 5)
        #expect(BatteryState(powerSources: [ups, mouse]) == nil)
        #expect(BatteryState(powerSources: [ups, mouse, description()]) == state(64))
        #expect(BatteryState(powerSources: []) == nil)
    }

    @Test(arguments: [kIOPSTypeKey, kIOPSCurrentCapacityKey, kIOPSMaxCapacityKey, kIOPSPowerSourceStateKey])
    func saysNothingWithoutANeededKey(key: String) {
        var description = description()
        description[key] = nil
        #expect(BatteryState(powerSources: [description]) == nil)
    }

    @Test func treatsMissingFlagsAsFalseAndAMissingPresenceAsPresent() {
        var description = description(source: kIOPSACPowerValue)
        description[kIOPSIsChargingKey] = nil
        description[kIOPSIsPresentKey] = nil
        #expect(BatteryState(powerSources: [description]) == state(64, plugged: true))
    }

    @Test func ignoresAnAbsentBatteryAndAnEmptyMaximum() {
        var absent = description()
        absent[kIOPSIsPresentKey] = false
        #expect(BatteryState(powerSources: [absent]) == nil)
        #expect(BatteryState(powerSources: [description(max: 0)]) == nil)
    }

    @Test(arguments: [(100, 4), (88, 4), (87, 3), (63, 3), (62, 2), (38, 2), (37, 1), (21, 1)])
    func showsTheNearestLevel(percent: Int, quarter: Int) {
        #expect(state(percent).symbol == "battery.\(quarter * 25)percent")
        #expect(state(percent).severity == .normal)
    }

    @Test func changesBothSeverityAndSymbolAtTwentyAndTen() {
        #expect([21, 20, 11, 10].map { state($0).severity } == [.normal, .low, .low, .critical])
        #expect(state(20).symbol == "battery.25percent")
        #expect(state(11).symbol == "battery.25percent")
        #expect(state(10).symbol == "battery.0percent")
        // 21 and 20 share a level, so the views add a mark from `low` on.
    }

    @Test func isNeverLowWhilePluggedIn() {
        #expect(state(5, plugged: true).severity == .normal)
        #expect(state(5, plugged: true).symbol == "battery.0percent")
    }

    @Test func showsChargingOnlyWhileCharging() {
        #expect(state(30, plugged: true, charging: true).symbol == "battery.100percent.bolt")
        #expect(state(80, plugged: true).symbol == "battery.75percent")
    }

    @Test func namesWhatTheBatteryIsDoing() {
        #expect(state(50).activity == .onBattery)
        #expect(state(50, plugged: true, charging: true).activity == .charging)
        #expect(state(80, plugged: true).activity == .pluggedIn)
        #expect(state(100, plugged: true, charged: true).activity == .charged)
    }
}
