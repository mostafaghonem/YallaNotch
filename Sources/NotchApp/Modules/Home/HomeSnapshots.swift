#if DEBUG
import NotchCore
import SwiftUI

extension HomeModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        let date = SnapshotScene.date
        func tab(_ id: ModuleID, _ symbol: String, card: AnyView? = nil, badge: Int? = nil) -> SampleModule {
            SampleModule(
                id, tab: ModuleTab(symbol: symbol, titleKey: "tab.title", table: "Home"), badge: badge,
                homeCard: card)
        }

        /// The real modules on fixed data. None is started, and the timer keeps nothing.
        func music(_ title: String?, _ artist: String = "") -> MusicModule {
            let track = title.map {
                NowPlayingState(
                    title: $0, artist: artist, duration: 247, elapsed: 83, timestamp: date, isPlaying: true)
            }
            return .fixture(
                context: context, track: track, artwork: track == nil ? nil : MusicModule.fixtureArtwork(),
                date: date)
        }
        func timer(_ setUp: (TimerModule, (TimeInterval) -> Void) -> Void = { _, _ in }) -> TimerModule {
            var now = date
            let module = TimerModule(
                context: context, defaults: ForgetfulDefaults(), clock: { now }, playSound: {}, ticks: false)
            setUp(module) { now += $0 }
            return module
        }
        func battery(_ percent: Int) -> BatteryModule {
            let module = BatteryModule(context: context)
            module.update(
                BatteryState(percent: percent, isPluggedIn: false, isCharging: false, isCharged: false), now: date)
            return module
        }

        let night = music(text("Night Drive", "ليالي القاهرة"), text("Amber Fields", "عمر خيرت"))
        let long = music(
            text("A very long song title that goes on", "عنوان أغنية طويل جدًا لا ينتهي أبدًا"),
            text("An equally long artist name", "اسم فنان طويل بالقدر نفسه"))
        let countdown = timer { module, wait in
            module.perform { $0.start(now: $1) }
            wait(408)
        }
        let longBreak = timer { module, wait in
            module.perform { engine, _ in
                engine.select(.pomodoro(PomodoroConfig()))
                for _ in 0..<7 { engine.skip() }
            }
            module.perform { $0.start(now: $1) }
            wait(60)
            module.perform { $0.pause(now: $1) }
        }
        let event = AnyView(SampleEventCard(
            title: text("Design review", "مراجعة التصميم"),
            time: text("11:00 – 11:30", "١١:٠٠ – ١١:٣٠"),
            countdown: text("in 18 min", "بعد ١٨ دقيقة")))
        let longEvent = AnyView(SampleEventCard(
            title: text("Quarterly planning with the whole team", "التخطيط الفصلي مع الفريق بأكمله"),
            time: text("12:00 – 13:30", "١٢:٠٠ – ١٣:٣٠"), countdown: text("in 1 hr", "بعد ساعة")))

        func home(_ features: [any NotchModule], geometry: NotchGeometry = SnapshotScene.notched) -> AnyView {
            let home = HomeModule(context: context, features: features, fixedDate: date)
            return SnapshotScene.expanded(
                context: context, modules: [home] + features, tab: .home, geometry: geometry)
        }
        /// All six tabs. Calendar, tray and camera are samples until they exist.
        func features(
            _ music: MusicModule, _ timer: TimerModule, event: AnyView? = nil, percent: Int = 82
        ) -> [any NotchModule] {
            [
                music, timer, tab(.calendar, "calendar", card: event), tab(.tray, "tray", badge: 3),
                tab(.camera, "web.camera"), battery(percent),
            ]
        }

        return [
            ("home-0-cards", home(features(music(nil), timer()))),
            ("home-1-card", home(features(night, timer()))),
            ("home-real", home(features(night, countdown))),
            ("home-real-long", home(features(long, longBreak, percent: 20))),
            ("home-3-cards", home(features(night, countdown, event: event))),
            ("home-too-wide", home(features(long, longBreak, event: longEvent))),
            ("home-no-notch", home(features(night, countdown), geometry: SnapshotScene.plain)),
            ("home-shipping", home([])),
        ]
    }
}
#endif
