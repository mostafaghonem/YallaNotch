#if DEBUG
import NotchCore
import SwiftUI

extension HomeModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        let date = SnapshotScene.date
        func tab(_ id: ModuleID, _ symbol: String, badge: Int? = nil) -> SampleModule {
            SampleModule(id, tab: ModuleTab(symbol: symbol, titleKey: "tab.title", table: "Home", tint: .yellow), badge: badge)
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
        /// The real calendar module, with one event that starts `minutes` after `now`.
        func calendar(_ title: String?, in minutes: Double = 18, now: Date = date) -> CalendarModule {
            let start = now.addingTimeInterval(minutes * 60)
            let events = title.map {
                [CalendarEvent(
                    id: $0, title: $0, start: start, end: start.addingTimeInterval(1800), isAllDay: false,
                    isDeclined: false, colour: CalendarColour(red: 0.65, green: 0.45, blue: 0.9))]
            }
            return .fixture(context: context, events: events ?? [], now: now)
        }
        let review = text("Design review", "مراجعة التصميم")
        let planning = text("Quarterly planning with the whole team", "التخطيط الفصلي مع الفريق بأكمله")
        /// Wednesday 23 September 2026, among the widest dates there are.
        let wide = date.addingTimeInterval(-90 * 86400)

        func home(
            _ features: [any NotchModule], geometry: NotchGeometry = SnapshotScene.notched, on day: Date = date
        ) -> AnyView {
            let home = HomeModule(context: context, features: features, fixedDate: day)
            return SnapshotScene.expanded(
                context: context, modules: [home] + features, tab: .home, geometry: geometry)
        }
        /// All six tabs. Tray and camera are samples until they exist.
        func features(
            _ music: MusicModule, _ timer: TimerModule, _ event: CalendarModule? = nil, percent: Int = 82
        ) -> [any NotchModule] {
            [
                music, timer, event ?? calendar(nil), tab(.tray, "tray", badge: 3), tab(.camera, "web.camera"),
                battery(percent),
            ]
        }

        /// A made-up note, as the prayer module will give one.
        func note(_ english: String, _ arabic: String) -> SampleModule {
            SampleModule(.prayer, homeNote: text(english, arabic))
        }
        let short = note("Asr in 1:12", "العصر بعد ١:١٢")
        let endless = note(
            "Maghrib in 2 hours and 35 minutes, Alexandria time",
            "المغرب بعد ساعتين وخمس وثلاثين دقيقة بتوقيت الإسكندرية")
        /// The tabs of the features to come, so that there are nine.
        let coming: [any NotchModule] = [
            tab(.tasks, "checklist", badge: 4), tab(.prayer, "moon.stars"), tab(.sessions, "terminal"),
        ]
        func homeHiding(_ hidden: Set<ModuleID>, _ features: [any NotchModule]) -> AnyView {
            let settings = AppSettings(defaults: BlankDefaults())
            settings.theme = context.settings.theme
            settings.language = context.settings.language
            settings.hiddenTabs = hidden
            let hiding = ModuleContext(
                settings: settings, l10n: context.l10n, postAlert: { _ in },
                retractAlert: { _ in }, openTab: { _ in },
                setPinned: { _ in })
            let home = HomeModule(context: hiding, features: features, fixedDate: date)
            return SnapshotScene.expanded(context: hiding, modules: [home] + features, tab: .home)
        }

        return [
            ("home-note-alone", home([short])),
            ("home-note-alone-long", home([endless])),
            ("home-note-1-card", home(features(night, timer()) + [short])),
            ("home-note-3-cards", home(features(night, countdown, calendar(review)) + [short])),
            ("home-note-3-cards-long", home(features(long, longBreak, calendar(planning)) + [endless])),
            ("home-note-widest", home(
                features(long, longBreak, calendar(review, in: 678, now: wide)) + [endless], on: wide)),
            ("home-note-no-notch", home(features(night, countdown) + [short], geometry: SnapshotScene.plain)),
            ("home-nine-tabs", home(features(night, countdown, calendar(review)) + coming + [short])),
            ("home-hidden-tabs", homeHiding(
                [.music, .camera], features(night, countdown, calendar(review)) + coming + [short])),
            ("home-two-tabs", homeHiding(
                Set(ModuleID.hideableTabs).subtracting([.timer]), features(night, countdown) + coming)),
            ("home-0-cards", home(features(music(nil), timer()))),
            ("home-1-card", home(features(night, timer()))),
            ("home-real", home(features(night, countdown))),
            ("home-real-long", home(features(long, longBreak, percent: 20))),
            ("home-3-cards", home(features(night, countdown, calendar(review)))),
            ("home-3-cards-long", home(features(long, longBreak, calendar(planning)))),
            ("home-3-cards-wide-date", home(features(long, countdown, calendar(planning, now: wide)), on: wide)),
            ("home-3-cards-widest", home(features(long, longBreak, calendar(review, in: 678, now: wide)), on: wide)),
            ("home-event-only", home(features(music(nil), timer(), calendar(planning)))),
            ("home-2-cards-event", home(features(night, timer(), calendar(planning)))),
            ("home-no-notch", home(features(night, countdown), geometry: SnapshotScene.plain)),
            ("home-shipping", home([])),
        ]
    }
}
#endif
