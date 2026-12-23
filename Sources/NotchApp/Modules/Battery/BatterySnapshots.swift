#if DEBUG
import NotchCore
import SwiftUI

extension BatteryModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        /// A module that has read `state`, or a Mac without a battery. It is never started.
        func module(_ state: BatteryState?) -> BatteryModule {
            let module = BatteryModule(context: context)
            module.update(state, now: SnapshotScene.date)
            return module
        }
        func state(
            _ percent: Int, plugged: Bool = false, charging: Bool = false, charged: Bool = false
        ) -> BatteryState {
            BatteryState(percent: percent, isPluggedIn: plugged, isCharging: charging, isCharged: charged)
        }
        func header(_ state: BatteryState?) -> AnyView {
            let battery = module(state)
            let home = HomeModule(context: context, features: [battery], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, battery], tab: .home)
        }
        func alert(_ alert: BatteryAlert, _ percent: Int, geometry: NotchGeometry = SnapshotScene.notched) -> AnyView {
            SnapshotScene.closed(
                context: context,
                alert: module(nil).notchAlert(alert, percent: percent, now: SnapshotScene.date), geometry: geometry)
        }

        return [
            ("battery-header", header(state(82))),
            ("battery-header-charging", header(state(45, plugged: true, charging: true))),
            ("battery-header-plugged-in", header(state(80, plugged: true))),
            ("battery-header-charged", header(state(100, plugged: true, charged: true))),
            ("battery-header-low", header(state(20))),
            ("battery-header-very-low", header(state(10))),
            ("battery-header-none", header(nil)),
            ("battery-alert-plugged-in", alert(.pluggedIn(isCharging: false), 100)),
            ("battery-alert-charging", alert(.pluggedIn(isCharging: true), 45)),
            ("battery-alert-low", alert(.lowBattery(threshold: 20), 20)),
            ("battery-alert-very-low", alert(.lowBattery(threshold: 10), 8)),
            ("battery-alert-no-notch", alert(.lowBattery(threshold: 10), 8, geometry: SnapshotScene.plain)),
        ]
    }
}
#endif
