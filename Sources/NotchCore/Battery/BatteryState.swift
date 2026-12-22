import IOKit.ps

/// How low the battery is, which only matters while it is not plugged in.
public enum BatterySeverity: Equatable, Sendable {
    case normal, low, critical

    public static let lowThreshold = 20
    public static let criticalThreshold = 10
}

/// One reading of the Mac's own battery.
public struct BatteryState: Equatable, Sendable {
    public enum Activity: Equatable, Sendable {
        /// `pluggedIn` is on the cable and not charging, as under optimised charging.
        case onBattery, charging, pluggedIn, charged
    }

    /// 0 to 100.
    public let percent: Int
    public let isPluggedIn: Bool
    public let isCharging: Bool
    public let isCharged: Bool

    public init(percent: Int, isPluggedIn: Bool, isCharging: Bool, isCharged: Bool) {
        self.percent = percent
        self.isPluggedIn = isPluggedIn
        self.isCharging = isCharging
        self.isCharged = isCharged
    }

    /// The internal battery among IOKit's power source descriptions. Nil when there is none, or
    /// it does not say how full it is or what it runs on: a guess could raise a false alarm.
    public init?(powerSources: [[String: Any]]) {
        let internalBattery = powerSources.first {
            $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType && $0[kIOPSIsPresentKey] as? Bool != false
        }
        guard let source = internalBattery,
            let current = source[kIOPSCurrentCapacityKey] as? Int,
            let maximum = source[kIOPSMaxCapacityKey] as? Int, maximum > 0,
            let supply = source[kIOPSPowerSourceStateKey] as? String
        else { return nil }
        let isPluggedIn = supply == kIOPSACPowerValue
        let percent = (Double(current) * 100 / Double(maximum)).rounded()
        self.init(
            percent: Int(min(max(percent, 0), 100)), isPluggedIn: isPluggedIn,
            isCharging: isPluggedIn && source[kIOPSIsChargingKey] as? Bool == true,
            isCharged: isPluggedIn && source[kIOPSIsChargedKey] as? Bool == true)
    }

    public var activity: Activity {
        if isCharged { return .charged }
        if isCharging { return .charging }
        return isPluggedIn ? .pluggedIn : .onBattery
    }

    public var severity: BatterySeverity {
        if isPluggedIn || percent > BatterySeverity.lowThreshold { return .normal }
        return percent > BatterySeverity.criticalThreshold ? .low : .critical
    }

    /// The SF Symbol: the nearest quarter, or the bolt while charging. When low it is fixed per
    /// severity, so that it changes exactly where the colour does.
    public var symbol: String {
        if activity == .charging { return "battery.100percent.bolt" }
        let quarter =
            switch severity {
            case .normal: (percent * 4 + 50) / 100
            case .low: 1
            case .critical: 0
            }
        return "battery.\(quarter * 25)percent"
    }
}
