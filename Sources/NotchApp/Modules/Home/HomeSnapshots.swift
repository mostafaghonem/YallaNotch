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

        return everything(context: context) + [
            ("home-nine-tabs", home(features(night, countdown, calendar(review)) + coming)),
            ("home-hidden-tabs", homeHiding(
                [.music, .camera], features(night, countdown, calendar(review)) + coming)),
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

    /// Every module of the registry, in its order, so that the tab bar has its twelve tabs: once
    /// with something on every card, and once with nothing but the ring. All real modules on fixed
    /// data: none is started, and nothing is read from disk or written.
    private static func everything(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        let cairo = PrayerCity.cairo.timeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = cairo
        /// 47 minutes before Maghrib of the snapshots' day.
        let calculator = PrayerCalculator(
            city: .cairo, method: context.settings.prayerMethod, asr: context.settings.asrRule)
        let maghrib = calculator.day(containing: SnapshotScene.date)?.first { $0.prayer == .maghrib }?.date
        let now = (maghrib ?? SnapshotScene.date).addingTimeInterval(-47 * 60)

        func scene(isBusy: Bool) -> AnyView {
            let track = NowPlayingState(
                title: text("Night Drive", "ليالي القاهرة"), artist: text("Amber Fields", "عمر خيرت"),
                duration: 247, elapsed: 83, timestamp: now, isPlaying: true)
            let music = MusicModule.fixture(
                context: context, track: isBusy ? track : nil,
                artwork: isBusy ? MusicModule.fixtureArtwork() : nil, date: now)

            var time = now.addingTimeInterval(-408)
            let timer = TimerModule(
                context: context, defaults: ForgetfulDefaults(), clock: { time }, playSound: {}, ticks: false)
            if isBusy { timer.perform { $0.start(now: $1) } }
            time = now

            let start = now.addingTimeInterval(18 * 60)
            let review = CalendarEvent(
                id: "review", title: text("Design review", "مراجعة التصميم"), start: start,
                end: start.addingTimeInterval(1800), isAllDay: false, isDeclined: false,
                colour: CalendarColour(red: 0.65, green: 0.45, blue: 0.9))
            let events = CalendarModule.fixture(context: context, events: isBusy ? [review] : [], now: now)

            let parts = calendar.dateComponents([.hour, .minute], from: now)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            func task(_ title: String, from: Int, minutes: Int, done: Bool = false) -> TaskItem {
                TaskItem(
                    title: title, day: TaskDay(year: 2026, month: 12, day: 22),
                    from: ClockTime.midnight.adding(minutes: from),
                    to: ClockTime.midnight.adding(minutes: from + minutes), isDone: done)
            }
            let tasks = TasksModule(context: context, file: nil, clock: { now }, calendar: { calendar })
            if isBusy {
                tasks.preview([
                    task(text("Stand-up with the team", "اجتماع الفريق القصير"), from: 9 * 60, minutes: 30, done: true),
                    task(text("Write the weekly report", "كتابة التقرير الأسبوعي"), from: minute - 30, minutes: 60),
                    task(text("Call the bank", "الاتصال بالبنك"), from: minute + 90, minutes: 30),
                    task(text("Buy a birthday present", "شراء هدية عيد الميلاد"), from: minute + 180, minutes: 45),
                ])
            }

            let prayer = PrayerModule(
                context: context, clock: { now }, macZone: { cairo }, player: PrayerPlayer(isAudible: false),
                ticks: false)
            let tray = TrayModule.fixture(
                context: context, names: isBusy ? [text("Report.pdf", "تقرير.pdf"), "Notes.txt"] : [])
            let clipboard = ClipboardModule(
                context: context,
                clipboard: SharedClipboard(settings: context.settings) {
                    preconditionFailure("A snapshot opened a clipboard.")
                })
            let notes = NotesModule(
                context: context, file: nil, defaults: ForgetfulDefaults(), clock: { now },
                clipboard: { preconditionFailure("A snapshot opened a clipboard.") })
            let battery = BatteryModule(context: context)
            battery.update(
                BatteryState(percent: 82, isPluggedIn: false, isCharging: false, isCharged: false), now: now)

            let features: [any NotchModule] = [
                music, timer, events, tasks, prayer, tray, clipboard, notes,
                CameraModule.fixture(context: context),
                SessionsModule.fixture(context: context, scan: SessionScan(sessions: [], unreadable: [])),
                QuickSettingsModule.fixture(context: context, now: now, isKeepingAwake: isBusy), battery,
            ]
            let home = HomeModule(context: context, features: features, fixedDate: now)
            return AnyView(
                SnapshotScene.expanded(context: context, modules: [home] + features, tab: .home)
                    .environment(\.timeZone, cairo))
        }

        return [("home-everything", scene(isBusy: true)), ("home-everything-calm", scene(isBusy: false))]
    }
}
#endif
