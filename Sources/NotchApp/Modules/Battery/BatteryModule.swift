import Foundation
import NotchCore
import Observation
import SwiftUI

/// The charge in the panel's header, and an alert on plugging in and when it runs low.
@Observable
final class BatteryModule: NotchModule {
    let id = ModuleID.battery
    /// Nil on a Mac without a battery, and while stopped.
    private(set) var state: BatteryState?
    @ObservationIgnored private let l10n: L10n
    @ObservationIgnored private let postAlert: (NotchAlert) -> Void
    @ObservationIgnored private let updateAlert: (NotchAlert) -> Void
    /// The latest plugged-in alert, whose text changes when the charging starts.
    @ObservationIgnored private var pluggedInAlert: NotchAlert?
    /// Kept across `stop()`, so that a restart does not repeat an alert.
    @ObservationIgnored private var policy = BatteryAlertPolicy()
    @ObservationIgnored private var monitor: PowerSourceMonitor?
    @ObservationIgnored private var firstReading: Task<Void, Never>?

    init(context: ModuleContext) {
        l10n = context.l10n
        postAlert = context.postAlert
        updateAlert = context.updateAlert
    }

    var headerAccessory: AnyView? {
        state.map { AnyView(BatteryAccessory(state: $0, l10n: l10n)) }
    }

    func start() {
        guard monitor == nil else { return }
        let monitor = PowerSourceMonitor { [weak self] in self?.refresh() }
        monitor.start()
        self.monitor = monitor
        // One turn later: modules start before the displays that show their alerts.
        firstReading = Task { [weak self] in
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    func stop() {
        firstReading?.cancel()
        firstReading = nil
        monitor?.stop()
        monitor = nil
        state = nil
    }

    /// Takes a new reading. IOKit also reports changes that are not ours, such as time remaining.
    func update(_ new: BatteryState?, now: Date) {
        guard new != state else { return }
        let old = state
        state = new
        guard let new else { return }
        for alert in policy.alerts(from: old, to: new, now: now) {
            if alert == .chargingStarted {
                // Dated as the first, so that the change keeps it waiting no longer.
                guard let first = pluggedInAlert else { continue }
                updateAlert(notchAlert(alert, percent: new.percent, now: first.createdAt, id: first.id))
            } else {
                let posted = notchAlert(alert, percent: new.percent, now: now)
                if case .pluggedIn = alert { pluggedInAlert = posted }
                postAlert(posted)
            }
        }
    }

    func notchAlert(_ alert: BatteryAlert, percent: Int, now: Date, id: UUID = UUID()) -> NotchAlert {
        let kind: AlertKind
        let symbol: String
        let key: String
        let tint: AlertTint
        switch alert {
        case .pluggedIn(isCharging: false):
            (kind, symbol, key, tint) = (.charging, "bolt.fill", "alert.pluggedIn", .positive)
        case .pluggedIn(isCharging: true), .chargingStarted:
            (kind, symbol, key, tint) = (.charging, "bolt.fill", "alert.charging", .positive)
        case .lowBattery(BatterySeverity.criticalThreshold):
            (kind, symbol, key, tint) = (.lowBattery, "battery.0percent", "alert.veryLow", .critical)
        case .lowBattery:
            (kind, symbol, key, tint) = (.lowBattery, "battery.25percent", "alert.low", .warning)
        }
        return NotchAlert(
            id: id, kind: kind, symbol: symbol, message: l10n(key, table: "Battery"),
            trailing: l10n.percent(percent), tint: tint, createdAt: now, trailingTint: tint)
    }

    private func refresh() {
        update(PowerSourceMonitor.read(), now: Date())
    }
}
