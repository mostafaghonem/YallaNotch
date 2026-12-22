import Foundation

public enum BatteryAlert: Equatable, Sendable {
    case charging
    case lowBattery(threshold: Int)
}

/// Decides which change of the battery is worth an alert. It remembers which thresholds have
/// had theirs, so that a level wobbling around one does not repeat it.
public struct BatteryAlertPolicy: Equatable, Sendable {
    private static let thresholds = [BatterySeverity.lowThreshold, BatterySeverity.criticalThreshold]
    /// A loose cable plugs in again and again.
    private static let chargingInterval: TimeInterval = 10

    /// Passed already. Plugging in clears them.
    private var passed: Set<Int> = []
    private var lastChargingAlert: Date?

    public init() {}

    /// `old` is the reading before, nil for the first one.
    public mutating func alerts(from old: BatteryState?, to new: BatteryState, now: Date) -> [BatteryAlert] {
        if new.isPluggedIn {
            passed = []
            guard let old, !old.isPluggedIn else { return [] }
            if let last = lastChargingAlert, now.timeIntervalSince(last) < Self.chargingInterval { return [] }
            lastChargingAlert = now
            return [.charging]
        }
        let reached = Self.thresholds.filter { new.percent <= $0 }
        let fresh = reached.filter { !passed.contains($0) }
        passed.formUnion(reached)
        // Only the lowest, when a reading jumps over several.
        guard let threshold = fresh.min() else { return [] }
        if let old {
            // Unplugging below a threshold is not a fall through it.
            guard old.percent > threshold else { return [] }
        } else {
            guard threshold == BatterySeverity.criticalThreshold else { return [] }
        }
        return [.lowBattery(threshold: threshold)]
    }
}
