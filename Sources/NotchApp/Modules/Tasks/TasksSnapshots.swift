#if DEBUG
import NotchCore
import SwiftUI

extension TasksModule: SnapshotProviding {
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
        /// A task of December 2026, on the 22nd unless another day is given. A day after the 31st
        /// runs on into January.
        func task(_ title: String, _ from: (Int, Int), _ to: (Int, Int), day: Int = 22, done: Bool = false) -> TaskItem {
            TaskItem(
                title: title, day: TaskDay(year: 2026, month: 12, day: 1).adding(days: day - 1),
                from: ClockTime.midnight.adding(minutes: from.0 * 60 + from.1),
                to: ClockTime.midnight.adding(minutes: to.0 * 60 + to.1), isDone: done)
        }
        /// Keeps nothing and reads no clock of the machine.
        func module(
            _ items: [TaskItem], title: String = "", editing: Int? = nil, deleted: Int? = nil, hovered: Int? = nil,
            picked: TaskDay? = nil, month: TaskMonth? = nil, isPicking: Bool = false, flashed: Int? = nil,
            at now: Date = date
        ) -> TasksModule {
            let module = TasksModule(context: context, file: nil, clock: { now }, calendar: { calendar })
            module.preview(
                items, title: title, editing: editing.map { items[$0].id }, deleted: deleted.map { items[$0].id },
                hovered: hovered.map { items[$0].id }, picked: picked, month: month, isPicking: isPicking,
                flashed: flashed.map { items[$0].id })
            return module
        }
        func tab(_ tasks: TasksModule) -> AnyView {
            let home = HomeModule(context: context, features: [], fixedDate: date)
            return SnapshotScene.expanded(context: context, modules: [home, tasks], tab: .tasks)
        }
        /// A module whose file in a temporary folder is damaged, or cannot be read at all.
        func troubled(damaged: Bool) -> TasksModule {
            let folder = FileManager.default.temporaryDirectory.appending(path: "tasks-snapshot-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: folder) }
            let file = folder.appending(path: "tasks.json")
            // A folder where the file should be cannot be read.
            try? FileManager.default.createDirectory(
                at: damaged ? folder : file, withIntermediateDirectories: true)
            if damaged { try? Data("damaged".utf8).write(to: file) }
            let module = TasksModule(context: context, file: file, clock: { date }, calendar: { calendar })
            module.previewLoad()
            return module
        }
        /// Saved ten minutes before midnight with the next quarter hour, so it is tomorrow's.
        func savedForTomorrow() -> TasksModule {
            let night = module([], at: date.addingTimeInterval(13 * 3600 + 8 * 60))
            night.title = say("Water the plants", "سقي النباتات")
            night.save()
            return night
        }
        func home(_ tasks: TasksModule, others: [any NotchModule] = []) -> AnyView {
            let features = others + [tasks]
            let home = HomeModule(context: context, features: features, fixedDate: date)
            return SnapshotScene.expanded(context: context, modules: [home] + features, tab: .home)
        }

        let standup = task(say("Stand-up with the team", "اجتماع الفريق القصير"), (9, 0), (9, 30), done: true)
        let report = task(say("Write the weekly report", "كتابة التقرير الأسبوعي"), (10, 30), (11, 30))
        let call = task(say("Call the bank", "الاتصال بالبنك"), (10, 0), (10, 45))
        let review = task(say("Design review", "مراجعة التصميم"), (10, 40), (12, 0))
        let gym = task(say("Gym", "النادي الرياضي"), (18, 0), (19, 0))
        let day = [standup, report, gym]
        let overlapping = [call, report, review, gym]
        let many = (0..<14).map { task(say("Task \($0 + 1)", "مهمة \($0 + 1)"), (7 + $0, 0), (7 + $0, 45)) }
        let old = [
            task(say("Send the invoice", "إرسال الفاتورة"), (15, 0), (16, 0), day: 21),
            task(say("Book the flights", "حجز تذاكر الطيران"), (11, 0), (12, 0), day: 19),
        ]
        let english = "Prepare the quarterly financial report and send it to every member of the board before lunch"
        let arabic = "إعداد التقرير المالي الربع سنوي وإرساله إلى جميع أعضاء مجلس الإدارة قبل موعد الغداء بوقت كافٍ"
        let mixed = "مراجعة ملف Quarterly report final v3 مع فريق Design قبل الإرسال إلى العميل يوم الخميس"
        let long = [
            task(english, (10, 0), (11, 0)), task(arabic, (11, 0), (12, 0)), task(mixed, (12, 0), (13, 0)),
        ]

        func event() -> CalendarModule {
            let start = date.addingTimeInterval(18 * 60)
            return .fixture(
                context: context,
                events: [CalendarEvent(
                    id: "review", title: say("Design review", "مراجعة التصميم"), start: start,
                    end: start.addingTimeInterval(1800), isAllDay: false, isDeclined: false,
                    colour: CalendarColour(red: 0.65, green: 0.45, blue: 0.9))],
                now: date)
        }
        func countdown() -> TimerModule {
            let module = TimerModule(
                context: context, defaults: ForgetfulDefaults(), clock: { date }, playSound: {}, ticks: false)
            module.perform { $0.start(now: $1) }
            return module
        }

        let alerting = module([])
        func alert(_ item: TaskItem) -> AnyView {
            SnapshotScene.closed(context: context, alert: alerting.alert(for: item, date: date))
        }
        let soon = task(say("Lunch with Sara", "الغداء مع سارة"), (11, 15), (12, 15))

        let next = [
            task(say("Morning run", "الجري الصباحي"), (7, 0), (8, 0), day: 23),
            task(say("Team lunch", "غداء الفريق"), (13, 0), (14, 0), day: 23),
        ]

        /// The same groups, scrolled down to the later days.
        func lowerGroups() -> TasksModule {
            let lower = module([gym] + next + old)
            lower.previewTop = next[1].id
            return lower
        }

        let threeDays = [
            task(say("Morning run", "الجري الصباحي"), (7, 0), (8, 0), day: 23),
            task(say("Dentist", "طبيب الأسنان"), (9, 0), (9, 45), day: 24),
            task(say("Pay the rent", "دفع الإيجار"), (12, 0), (12, 30), day: 33),
        ]
        let tomorrow = TaskDay(year: 2026, month: 12, day: 23)
        let farDay = TaskDay(year: 2027, month: 1, day: 14)
        let title = say("Water the plants", "سقي النباتات")
        func lowerDays() -> TasksModule {
            let lower = module(threeDays)
            lower.previewTop = threeDays[1].id
            return lower
        }
        /// Home with the other cards of round 2 that exist.
        func crowded(_ tasks: TasksModule) -> AnyView {
            home(tasks, others: [
                MusicModule.fixture(
                    context: context,
                    track: NowPlayingState(
                        title: say("Night Drive", "ليالي القاهرة"), artist: say("Amber Fields", "عمر خيرت"),
                        duration: 247, elapsed: 83, timestamp: date, isPlaying: true),
                    artwork: MusicModule.fixtureArtwork(), date: date),
                countdown(), event(),
            ])
        }
        /// The card alone at a width of its own, on the surface's colour.
        func card(_ tasks: TasksModule, width: CGFloat) -> AnyView {
            let theme = Theme(context.settings.theme)
            return AnyView(
                TaskHomeCard(module: tasks)
                    .frame(width: width, height: Theme.Metrics.contentSize.height)
                    .padding(8)
                    .background(theme.surface.opacity(theme.surfaceOpacity))
                    .environment(\.theme, theme)
                    .environment(\.colorScheme, theme.colorScheme)
                    .environment(\.locale, context.l10n.locale)
                    .environment(\.layoutDirection, context.l10n.layoutDirection))
        }
        let four = [standup, report, gym, soon]
        let nine = [standup, call, report, review, soon, gym]
            + (0..<3).map { task(say("Later task \($0 + 1)", "مهمة لاحقة \($0 + 1)"), (19 + $0, 0), (19 + $0, 30)) }
        let allDone = [standup, task(report.title, (10, 30), (11, 30), done: true)]
        let running = [standup, call, task(say("Gym", "النادي الرياضي"), (18, 0), (19, 0))]
        let cards: [(String, [TaskItem])] = [
            ("0", []), ("1", [soon]), ("4", four), ("9", nine), ("running", running), ("done", allDone),
            ("long", long),
        ]
        let cardScenes = cards.flatMap { name, items in
            [260, 170].map { width in
                ("tasks-card-\(name)-\(width)", card(module(items), width: CGFloat(width)))
            }
        }

        let scenes: [(name: String, view: AnyView)] = [
            ("tasks-empty", tab(module([]))),
            ("tasks-running", tab(module(day))),
            ("tasks-overlapping", tab(module(overlapping))),
            ("tasks-long-list", tab(module(many))),
            ("tasks-earlier", tab(module([standup, gym] + old))),
            ("tasks-earlier-only", tab(module(old))),
            ("tasks-tomorrow", tab(module([standup, gym] + next))),
            ("tasks-tomorrow-only", tab(module(next))),
            ("tasks-three-groups", tab(module([gym] + next + old))),
            ("tasks-three-groups-scrolled", tab(lowerGroups())),
            ("tasks-three-later-days", tab(module([gym] + threeDays))),
            ("tasks-three-later-days-scrolled", tab(lowerDays())),
            ("tasks-day-tomorrow", tab(module(day, title: title, picked: tomorrow))),
            ("tasks-day-far", tab(module(day, title: title, picked: farDay))),
            ("tasks-day-picker", tab(module(day + threeDays, title: title, isPicking: true))),
            ("tasks-day-picker-six-weeks", tab(module(
                day + threeDays, title: title, picked: farDay, month: TaskMonth(year: 2027, month: 1),
                isPicking: true))),
            ("tasks-day-picker-six-weeks-may", tab(module(
                day, title: title, month: TaskMonth(year: 2027, month: 5), isPicking: true))),
            ("tasks-day-picker-past-task", tab(module([standup, gym] + old, editing: 2, isPicking: true))),
            // The narrowest the row gets: editing, something to undo, a date in another year.
            ("tasks-day-picker-narrowest-row", tab(module(
                long + threeDays, editing: 5, deleted: 1, picked: farDay, isPicking: true))),
            ("tasks-editing-other-day", tab(module(day + threeDays, editing: 4))),
            ("tasks-saved-for-another-day", tab(module([standup, gym] + next, flashed: 3))),
            ("tasks-adding", tab(module(day, title: say("Water the plants", "سقي النباتات")))),
            ("tasks-editing", tab(module(day, editing: 1))),
            ("tasks-hover-deleted", tab(module(day, deleted: 2, hovered: 1))),
            ("tasks-long-titles", tab(module(long))),
            ("tasks-long-title-editing", tab(module(long, editing: 2))),
            ("tasks-home-running", home(module(day))),
            ("tasks-home-soon", home(module([soon]))),
            ("tasks-home-long", home(module(long))),
            ("tasks-home-three-cards", home(module(day), others: [event(), countdown()])),
            ("tasks-home-three-cards-long", home(module(long), others: [event(), countdown()])),
            ("tasks-home-crowded", crowded(module(nine))),
            ("tasks-home-crowded-empty", crowded(module([]))),
            ("tasks-notice-damaged", tab(troubled(damaged: true))),
            ("tasks-notice-unreadable", tab(troubled(damaged: false))),
            ("tasks-notice-tomorrow", tab(savedForTomorrow())),
            ("tasks-alert", alert(review)),
            ("tasks-alert-long-english", alert(long[0])),
            ("tasks-alert-long-arabic", alert(long[1])),
            ("tasks-alert-long-mixed", alert(long[2])),
        ] + cardScenes
        // Once more with Increase Contrast, which only the shell's surface reads.
        let contrasted = scenes.filter { shown.contains($0.name) }.map { scene in
            ("contrast-\(scene.name)", AnyView(scene.view.environment(
                \.forcedAccessibility, ForcedAccessibility(increasedContrast: true))))
        }
        return scenes + contrasted
    }

    private static let shown: Set<String> = [
        "tasks-running", "tasks-day-picker", "tasks-day-picker-six-weeks", "tasks-day-picker-past-task",
        "tasks-three-later-days", "tasks-saved-for-another-day", "tasks-home-running", "tasks-home-crowded",
        "tasks-alert", "tasks-alert-long-mixed",
    ]
}
#endif
