#if DEBUG
import NotchCore
import SwiftUI

/// The closed states, and the shell around tabs that do not exist yet.
enum ShellSnapshots: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        func alert(_ kind: AlertKind, _ symbol: String, _ message: String, _ trailing: String, _ tint: AlertTint)
            -> NotchAlert
        {
            NotchAlert(
                kind: kind, symbol: symbol, message: message, trailing: trailing, tint: tint,
                createdAt: SnapshotScene.date)
        }
        let percent = 0.1.formatted(.percent.locale(context.l10n.locale))
        let elapsed = Duration.seconds(1500).formatted(.time(pattern: .minuteSecond).locale(context.l10n.locale))
        let low = alert(
            .lowBattery, "battery.25percent", text("Low battery, plug in the charger", "البطارية منخفضة، صِل الشاحن"),
            percent, .critical)
        let finished = alert(
            .timerFinished, "timer", text("Focus session finished", "انتهت جلسة التركيز"), elapsed, .warning)
        let charging = alert(.charging, "bolt.fill", context.l10n("demo.alert", table: "Shell"), percent, .positive)

        let timer = SampleModule(.timer, pill: ModulePill(
            kind: .timer, activatedAt: SnapshotScene.date,
            leading: AnyView(Image(systemName: "timer").font(Theme.Fonts.icon).foregroundStyle(Theme(.black).accent)),
            trailing: AnyView(Text(elapsed))))
        let music = SampleModule(.music, pill: ModulePill(
            kind: .music, activatedAt: SnapshotScene.date,
            leading: AnyView(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Theme(.black).textSecondary).frame(width: 20, height: 20)),
            trailing: AnyView(Image(systemName: "waveform").font(Theme.Fonts.icon))))

        // Nine tabs, named as the real ones are.
        let nine: [(ModuleID, String, String)] = [
            (.home, "house", "Home"), (.music, "music.note", "Music"), (.timer, "timer", "Timer"),
            (.calendar, "calendar", "Calendar"), (.tasks, "checklist", "Tasks"), (.prayer, "moon.stars", "Prayer"),
            (.tray, "tray", "Tray"), (.camera, "web.camera", "Camera"), (.sessions, "terminal", "Sessions"),
        ]
        let tabs = nine.map { id, symbol, table in
            SampleModule(id, tab: ModuleTab(symbol: symbol, titleKey: "tab.title", table: table))
        }
        func labelled(_ id: ModuleID, geometry: NotchGeometry = SnapshotScene.notched) -> AnyView {
            SnapshotScene.expanded(context: context, modules: tabs, tab: .tasks, geometry: geometry, labelled: id)
        }

        return [
            ("tab-label-first", labelled(.home)),
            ("tab-label-middle", labelled(.tasks)),
            ("tab-label-prayer", labelled(.prayer)),
            ("tab-label-last", labelled(.sessions)),
            ("tab-label-last-no-notch", labelled(.sessions, geometry: SnapshotScene.plain)),
            ("idle", SnapshotScene.closed(context: context)),
            ("pill-timer", SnapshotScene.closed(context: context, modules: [timer])),
            ("pill-music", SnapshotScene.closed(context: context, modules: [music])),
            ("alert-charging", SnapshotScene.closed(context: context, alert: charging)),
            ("alert-low-battery", SnapshotScene.closed(context: context, alert: low)),
            ("alert-timer", SnapshotScene.closed(context: context, alert: finished)),
            ("alert-no-notch", SnapshotScene.closed(context: context, alert: low, geometry: SnapshotScene.plain)),
        ]
    }
}
#endif
