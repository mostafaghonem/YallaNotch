import Foundation

public enum BatteryAlert: Equatable, Sendable {
    case pluggedIn(isCharging: Bool)
    /// The battery began to charge just after a `pluggedIn` alert that said it did not: that
    /// alert's text is out of date.
    case chargingStarted
    case lowBattery(threshold: Int)
}

/// Decides which change of the battery is worth an alert. It remembers which thresholds have
/// had theirs, so that a level wobbling around one does not repeat it.
public struct BatteryAlertPolicy: Equatable, Sendable {
    private static let thresholds = [BatterySeverity.lowThreshold, BatterySeverity.criticalThreshold]
    /// A loose cable plugs and unplugs again and again.
    private static let repeatInterval: TimeInterval = 10
    /// macOS often reports the plug a moment before the charging.
    private static let chargingDelay: TimeInterval = 5

    /// Passed already. Plugging in clears them.
    private var passed: Set<Int> = []
    private var lastChargingAlert: Date?
    private var lastCriticalAlert: Date?
    /// Since when a plugged-in alert has waited for the charging to start.
    private var awaitingCharge: Date?

    public init() {}

    /// `old` is the reading before, nil for the first one.
    public mutating func alerts(from old: BatteryState?, to new: BatteryState, now: Date) -> [BatteryAlert] {
        if new.isPluggedIn {
            passed = []
            let isCharging = new.activity == .charging
            guard let old, !old.isPluggedIn else {
                guard isCharging, let since = awaitingCharge else { return [] }
                awaitingCharge = nil
                return now.timeIntervalSince(since) <= Self.chargingDelay ? [.chargingStarted] : []
            }
            guard Self.isDue(lastChargingAlert, now: now) else { return [] }
            lastChargingAlert = now
            awaitingCharge = isCharging ? nil : now
            return [.pluggedIn(isCharging: isCharging)]
        }
        awaitingCharge = nil
        let reached = Self.thresholds.filter { new.percent <= $0 }
        let fresh = reached.filter { !passed.contains($0) }
        passed.formUnion(reached)
        // Only the lowest, when a reading jumps over several.
        guard let threshold = fresh.min() else { return [] }
        let isCritical = threshold == BatterySeverity.criticalThreshold
        if let old {
            // Falling through a threshold counts. Unplugging below one only does when very low.
            guard old.percent > threshold || (old.isPluggedIn && isCritical) else { return [] }
        } else {
            guard isCritical else { return [] }
        }
        if isCritical {
            guard Self.isDue(lastCriticalAlert, now: now) else { return [] }
            lastCriticalAlert = now
        }
        return [.lowBattery(threshold: threshold)]
    }

    private static func isDue(_ last: Date?, now: Date) -> Bool {
        last.map { now.timeIntervalSince($0) >= repeatInterval } ?? true
    }
}
