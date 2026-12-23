#if DEBUG
import NotchCore
import SwiftUI

/// An alert in the top row of the open panel, over the tab it is about and beside the header's
/// accessories.
enum OpenAlertSnapshots: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func say(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        let date = SnapshotScene.date
        let calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            return calendar
        }()
        /// A wider notch, as with "More Space": the least room a camera leaves beside the strip.
        let wideNotch = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169), safeAreaTop: 37,
            auxiliaryTopLeft: CGRect(x: 0, y: 1132, width: 790, height: 37),
            auxiliaryTopRight: CGRect(x: 1010, y: 1132, width: 790, height: 37), menuBarHeight: 37)

        func battery(_ percent: Int) -> BatteryModule {
            let module = BatteryModule(context: context)
            module.update(
                BatteryState(percent: percent, isPluggedIn: true, isCharging: true, isCharged: false), now: date)
            return module
        }
        func tasks(_ title: String) -> (TasksModule, NotchAlert) {
            let task = TaskItem(
                title: title, day: TaskDay(year: 2026, month: 12, day: 22),
                from: ClockTime.midnight.adding(minutes: 10 * 60 + 40),
                to: ClockTime.midnight.adding(minutes: 12 * 60), isDone: false)
            let module = TasksModule(context: context, file: nil, clock: { date }, calendar: { calendar })
            module.preview([task])
            return (module, module.alert(for: task, date: date))
        }
        /// The panel on `tab`, with the battery in its header and, when asked, Don't Sleep too.
        func panel(
            _ alert: NotchAlert, on tab: ModuleID, modules: [any NotchModule] = [], awake: Bool = false,
            geometry: NotchGeometry = SnapshotScene.notched
        ) -> AnyView {
            var features = modules + [battery(100)]
            if awake {
                features.append(QuickSettingsModule.fixture(context: context, now: date, isKeepingAwake: true))
            }
            let home = HomeModule(context: context, features: features, fixedDate: date)
            return SnapshotScene.expanded(
                context: context, modules: [home] + features, tab: tab, geometry: geometry, alert: alert)
        }

        let (review, reviewAlert) = tasks(say("Design review", "مراجعة التصميم"))
        let (long, longAlert) = tasks(say(
            "Prepare the quarterly financial report and send it to every member of the board",
            "إعداد التقرير المالي الربع سنوي وإرساله إلى جميع أعضاء مجلس الإدارة"))
        let tray = TrayModule.fixture(context: context, names: ["Report.pdf", "Notes.txt"])
        let link = LinksModule(context: context).notchAlert(now: date)
        let charging = battery(45).notchAlert(.pluggedIn(isCharging: true), percent: 45, now: date)
        let low = battery(10).notchAlert(.lowBattery(threshold: 10), percent: 8, now: date)
        // As the prayer module makes it.
        let prayer = NotchAlert(
            kind: .prayerTime, symbol: "moon.stars",
            message: context.l10n("alert.message", table: "Prayer", context.l10n("name.maghrib", table: "Prayer")),
            trailing: say("5:01 PM", "٥:٠١ م"), tint: .positive, createdAt: date, tab: .prayer, handlesClick: true)

        return [
            ("open-alert-task", panel(reviewAlert, on: .tasks, modules: [review])),
            ("open-alert-task-long", panel(longAlert, on: .tasks, modules: [long])),
            ("open-alert-prayer-home", panel(prayer, on: .home)),
            ("open-alert-airdrop-tray", panel(tray.sentAlert(files: 2, now: date), on: .tray, modules: [tray])),
            ("open-alert-link-home", panel(link, on: .home)),
            ("open-alert-charging-home", panel(charging, on: .home)),
            ("open-alert-low-battery-awake", panel(low, on: .home, awake: true)),
            ("open-alert-long-awake", panel(longAlert, on: .tasks, modules: [long], awake: true)),
            ("open-alert-long-wide-notch", panel(longAlert, on: .tasks, modules: [long], awake: true, geometry: wideNotch)),
            ("open-alert-no-notch", panel(reviewAlert, on: .tasks, modules: [review], geometry: SnapshotScene.plain)),
            ("open-alert-long-no-notch", panel(
                longAlert, on: .tasks, modules: [long], awake: true, geometry: SnapshotScene.plain)),
        ]
    }
}
#endif
