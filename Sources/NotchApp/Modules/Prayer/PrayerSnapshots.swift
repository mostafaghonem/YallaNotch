#if DEBUG
import NotchCore
import SwiftUI

extension PrayerModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        let cairo = PrayerCity.cairo.timeZone
        /// The snapshots' day, Tuesday 22 December 2026, at a time of Cairo's clock.
        func time(_ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = cairo
            let parts = DateComponents(year: 2026, month: 12, day: 22, hour: hour, minute: minute, second: second)
            return calendar.date(from: parts) ?? SnapshotScene.date
        }
        /// Settings of its own, for the scenes that choose something.
        func choosing(_ choose: (AppSettings) -> Void, post: @escaping (NotchAlert) -> Void = { _ in }) -> ModuleContext {
            let settings = AppSettings(defaults: BlankDefaults())
            settings.theme = context.settings.theme
            settings.language = context.settings.language
            choose(settings)
            return ModuleContext(
                settings: settings, l10n: context.l10n, postAlert: post,
                retractAlert: context.retractAlert, openTab: context.openTab,
                setPinned: context.setPinned)
        }
        /// Never started, silent, and on a clock that stands still.
        func module(_ context: ModuleContext, at now: Date, macZone: TimeZone = cairo) -> PrayerModule {
            PrayerModule(
                context: context, clock: { now }, macZone: { macZone },
                player: PrayerPlayer(isAudible: false), ticks: false)
        }
        /// The Mac's zone is Cairo's, as the clock on Home shows it.
        func inCairo(_ view: AnyView) -> AnyView {
            AnyView(view.environment(\.timeZone, cairo))
        }
        func tab(_ prayer: PrayerModule, _ context: ModuleContext) -> AnyView {
            let home = HomeModule(context: context, features: [], fixedDate: prayer.now)
            return inCairo(SnapshotScene.expanded(context: context, modules: [home, prayer], tab: .prayer))
        }
        func tab(at now: Date) -> AnyView {
            tab(module(context, at: now), context)
        }
        /// Home with the ring alone, or with a card from each of the others.
        func home(
            _ prayer: PrayerModule, _ context: ModuleContext, cards: Bool = true, long: Bool = false,
            geometry: NotchGeometry = SnapshotScene.notched
        ) -> AnyView {
            var features: [any NotchModule] = [prayer]
            if cards {
                let now = prayer.now
                func text(_ english: String, _ arabic: String) -> String {
                    SnapshotScene.text(english, arabic, context)
                }
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = cairo
                let track = NowPlayingState(
                    title: long
                        ? text("A very long song title that goes on", "عنوان أغنية طويل جدًا لا ينتهي أبدًا")
                        : text("Night Drive", "ليالي القاهرة"),
                    artist: text("Amber Fields", "عمر خيرت"),
                    duration: 247, elapsed: 83, timestamp: now, isPlaying: true)
                let timer = TimerModule(
                    context: context, defaults: ForgetfulDefaults(), clock: { now }, playSound: {}, ticks: false)
                timer.perform { $0.start(now: $1) }
                let event = CalendarEvent(
                    id: "review", title: text("Design review", "مراجعة التصميم"),
                    start: now.addingTimeInterval(1080), end: now.addingTimeInterval(2880), isAllDay: false,
                    isDeclined: false, colour: CalendarColour(red: 0.65, green: 0.45, blue: 0.9))
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
                let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                let tasks = TasksModule(context: context, file: nil, clock: { now }, calendar: { calendar })
                tasks.preview([
                    TaskItem(
                        title: text("Write the weekly report", "كتابة التقرير الأسبوعي"),
                        day: TaskDay(year: parts.year ?? 2026, month: parts.month ?? 12, day: parts.day ?? 22),
                        from: ClockTime.midnight.adding(minutes: max(0, minute - 10)),
                        to: ClockTime.midnight.adding(minutes: minute + 30), isDone: false)
                ])
                features = [
                    MusicModule.fixture(
                        context: context, track: track, artwork: MusicModule.fixtureArtwork(), date: now),
                    timer, CalendarModule.fixture(context: context, events: [event], now: now), tasks, prayer,
                ]
            }
            let home = HomeModule(context: context, features: features, fixedDate: prayer.now)
            return inCairo(SnapshotScene.expanded(
                context: context, modules: [home] + features, tab: .home, geometry: geometry))
        }
        /// Today's `prayer` in Cairo, as the module works it out.
        func moment(_ prayer: Prayer) -> Date {
            let calculator = PrayerCalculator(
                city: .cairo, method: context.settings.prayerMethod, asr: context.settings.asrRule)
            return calculator.day(containing: time(12, 0))?.first { $0.prayer == prayer }?.date
                ?? SnapshotScene.date
        }
        /// Home with the ring `left` seconds before `prayer`.
        func ring(_ prayer: Prayer, left: TimeInterval) -> AnyView {
            home(module(context, at: moment(prayer).addingTimeInterval(-left)), context)
        }
        func contrast(_ view: AnyView) -> AnyView {
            AnyView(view.environment(\.forcedAccessibility, ForcedAccessibility(increasedContrast: true)))
        }
        func pill(_ prayer: PrayerModule, _ context: ModuleContext) -> AnyView {
            SnapshotScene.closed(context: context, modules: [prayer])
        }

        let london = TimeZone(identifier: "Europe/London") ?? .gmt
        /// No city of the list is far enough north for a day without times, so this one is made up.
        let north = choosing {
            $0.prayerCity = PrayerCity(
                id: "stockholm", country: "SE", latitude: 78.2, longitude: 15.6, timeZoneID: "Arctic/Longyearbyen")
        }
        let always = choosing { $0.prayerPill = .always }
        /// A sound still playing on such a day. The player is silent: it opens no file.
        let sounding = module(north, at: time(12, 27))
        sounding.player.play(.standard)
        /// The widest names the list and the countdown have.
        let far = choosing { $0.prayerCity = PrayerCity.city(id: "sharm-el-sheikh") ?? .cairo }

        /// The alert the module itself posts as Maghrib comes.
        var posted: NotchAlert?
        let catching = choosing({ _ in }, post: { posted = $0 })
        var now = time(16, 50)
        let due = PrayerModule(
            context: catching, clock: { now }, macZone: { cairo }, player: PrayerPlayer(isAudible: false),
            ticks: false)
        now = time(17, 1)
        due.refresh()

        return [
            ("prayer-before-fajr", tab(at: time(3, 30))),
            ("prayer-midday", tab(at: time(12, 27))),
            ("prayer-last-half-hour", tab(at: time(14, 17, 20))),
            ("prayer-last-minute", tab(at: time(16, 59, 20))),
            ("prayer-after-isha", tab(at: time(19, 40))),
            ("prayer-ten-hours", tab(at: time(18, 24))),
            ("prayer-elsewhere", tab(module(far, at: time(12, 27), macZone: london), far)),
            ("prayer-playing", tab(due, catching)),
            ("prayer-no-times", tab(module(north, at: time(12, 27)), north)),
            ("prayer-no-times-playing", tab(sounding, north)),
            ("ring-4-hours", ring(.dhuhr, left: 4 * 3600)),
            ("ring-59-59", ring(.maghrib, left: 3599)),
            ("ring-9-41", ring(.maghrib, left: 581)),
            ("ring-0-01", ring(.maghrib, left: 1)),
            ("ring-after-prayer", ring(.maghrib, left: -1)),
            ("ring-before-fajr", home(module(context, at: time(3, 30)), context)),
            ("ring-ten-hours", home(module(context, at: time(18, 24)), context)),
            ("ring-long", home(module(context, at: time(18, 24)), context, long: true)),
            ("ring-alone", home(module(context, at: time(12, 27)), context, cards: false)),
            ("ring-no-notch", home(module(context, at: time(12, 27)), context, geometry: SnapshotScene.plain)),
            ("ring-no-times", home(module(north, at: time(12, 27)), north)),
            ("ring-no-times-alone", home(module(north, at: time(12, 27)), north, cards: false)),
            ("ring-contrast-4-hours", contrast(ring(.dhuhr, left: 4 * 3600))),
            ("ring-contrast-9-41", contrast(ring(.maghrib, left: 581))),
            ("ring-contrast-ten-hours", contrast(home(module(context, at: time(18, 24)), context, long: true))),
            ("ring-contrast-no-times", contrast(home(module(north, at: time(12, 27)), north))),
            ("prayer-pill", pill(module(context, at: time(14, 17, 20)), context)),
            ("prayer-pill-maghrib", pill(module(context, at: time(16, 59, 20)), context)),
            ("prayer-pill-sunrise-over", pill(module(always, at: time(7, 0)), always)),
            ("prayer-pill-long", pill(module(always, at: time(18, 24)), always)),
            ("prayer-alert", SnapshotScene.closed(context: catching, alert: posted)),
        ]
    }
}
#endif
