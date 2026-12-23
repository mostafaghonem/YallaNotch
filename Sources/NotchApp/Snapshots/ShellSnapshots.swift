#if DEBUG
import NotchCore
import SwiftUI

/// The closed states, and the shell around tabs that do not exist yet.
enum ShellSnapshots: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        func alert(
            _ kind: AlertKind, _ symbol: String, _ message: String, _ trailing: String, _ tint: AlertTint,
            _ trailingTint: AlertTint? = nil
        ) -> NotchAlert {
            NotchAlert(
                kind: kind, symbol: symbol, message: message, trailing: trailing, tint: tint,
                createdAt: SnapshotScene.date, trailingTint: trailingTint)
        }
        let percent = 0.1.formatted(.percent.locale(context.l10n.locale))
        let elapsed = Duration.seconds(1500).formatted(.time(pattern: .minuteSecond).locale(context.l10n.locale))
        let low = alert(
            .lowBattery, "battery.25percent", text("Low battery, plug in the charger", "البطارية منخفضة، صِل الشاحن"),
            percent, .critical, .critical)
        let finished = alert(
            .timerFinished, "timer", text("Focus session finished", "انتهت جلسة التركيز"), elapsed, .warning)
        let charging = alert(.charging, "bolt.fill", context.l10n("demo.alert", table: "Shell"), percent, .positive, .positive)
        // One each side of what one line holds beside the camera.
        let fits = alert(
            .timerFinished, "timer", text("Long break is over", "انتهت الاستراحة الطويلة"), elapsed, .warning)
        let tooLong = alert(
            .timerFinished, "timer", text("Your long break is over now", "انتهت فترة الاستراحة الطويلة الآن"),
            elapsed, .warning)

        let timer = SampleModule(.timer, pill: ModulePill(
            kind: .timer, activatedAt: SnapshotScene.date,
            leading: AnyView(Image(systemName: "timer").font(Theme.Fonts.icon).foregroundStyle(Theme(.black).tint(.orange))),
            trailing: AnyView(Text(elapsed))))
        let music = SampleModule(.music, pill: ModulePill(
            kind: .music, activatedAt: SnapshotScene.date,
            leading: AnyView(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Theme(.black).textSecondary).frame(width: 20, height: 20)),
            trailing: AnyView(Image(systemName: "waveform").font(Theme.Fonts.icon))))

        // Twelve tabs, as many as there will be, named as the real ones are.
        let twelve: [(ModuleID, String, String)] = [
            (.home, "house", "Home"), (.music, "music.note", "Music"), (.timer, "timer", "Timer"),
            (.calendar, "calendar", "Calendar"), (.tasks, "checklist", "Tasks"), (.prayer, "moon.stars", "Prayer"),
            (.tray, "tray", "Tray"), (.clipboard, "doc.on.clipboard", "Settings"), (.notes, "note.text", "Settings"),
            (.camera, "web.camera", "Camera"), (.sessions, "terminal", "Sessions"),
            (.quickSettings, "switch.2", "Settings"),
        ]
        let tabs = twelve.map { id, symbol, table in
            // A tab that is not built yet has its name only beside its switch.
            let key = table == "Settings" ? "tab.\(id.rawValue)" : "tab.title"
            return SampleModule(id, tab: ModuleTab(symbol: symbol, titleKey: key, table: table, tint: .yellow))
        }
        func labelled(_ id: ModuleID, geometry: NotchGeometry = SnapshotScene.notched) -> AnyView {
            SnapshotScene.expanded(context: context, modules: tabs, tab: .tasks, geometry: geometry, labelled: id)
        }

        // The shared tabs inside a tab, with two and three choices, on the surface and on a card.
        let shared = SampleModule(.timer, tab: ModuleTab(symbol: "timer", titleKey: "tab.title", table: "Timer", tint: .orange))
        let two: [InnerTabs<Int>.Item] = [
            .init(id: 0, title: text("Music", "الموسيقى"), symbol: "music.note"),
            .init(id: 1, title: text("Quran Radio", "إذاعة القرآن الكريم")),
        ]
        let three: [InnerTabs<Int>.Item] = [
            .init(id: 0, title: text("Timer", "المؤقّت"), symbol: "timer"),
            .init(id: 1, title: text("Pomodoro", "بومودورو"), symbol: "brain.head.profile"),
            .init(id: 2, title: text("Stopwatch", "ساعة الإيقاف"), symbol: "stopwatch"),
        ]
        var oneOff = three
        oneOff[2].disabledHelp = text("Reset first, then switch", "أعد التعيين أولًا ثم بدّل")
        shared.tabView = AnyView(VStack(spacing: 10) {
            InnerTabs(items: two, selection: .constant(1), label: text("Music", "الموسيقى"))
            InnerTabs(items: three, selection: .constant(0), label: text("Timer", "المؤقّت"))
            Card { InnerTabs(items: oneOff, selection: .constant(1), label: text("Timer", "المؤقّت")) }
                .fixedSize()
        })

        return [
            ("inner-tabs", SnapshotScene.expanded(context: context, modules: [shared], tab: .timer)),
            ("tab-label-first", labelled(.home)),
            ("tab-label-middle", labelled(.tasks)),
            ("tab-label-prayer", labelled(.prayer)),
            ("tab-label-last", labelled(.quickSettings)),
            ("tab-label-last-no-notch", labelled(.quickSettings, geometry: SnapshotScene.plain)),
            ("idle", SnapshotScene.closed(context: context)),
            ("pill-timer", SnapshotScene.closed(context: context, modules: [timer])),
            ("pill-music", SnapshotScene.closed(context: context, modules: [music])),
            ("alert-charging", SnapshotScene.closed(context: context, alert: charging)),
            ("alert-low-battery", SnapshotScene.closed(context: context, alert: low)),
            ("alert-timer", SnapshotScene.closed(context: context, alert: finished)),
            ("alert-fits-one-line", SnapshotScene.closed(context: context, alert: fits)),
            ("alert-two-lines", SnapshotScene.closed(context: context, alert: tooLong)),
            ("alert-no-notch", SnapshotScene.closed(context: context, alert: low, geometry: SnapshotScene.plain)),
        ]
    }
}
#endif
