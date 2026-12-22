#if DEBUG
import NotchCore
import SwiftUI

extension CalendarModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let today = calendar.startOfDay(for: SnapshotScene.date)

        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        /// `from` and `to` are hours after today's midnight.
        func event(
            _ title: String, _ from: Double, _ to: Double, allDay: Bool = false, colour: CalendarColour
        ) -> CalendarEvent {
            CalendarEvent(
                id: "\(title) \(from)", title: title, start: today.addingTimeInterval(from * 3600),
                end: today.addingTimeInterval(to * 3600), isAllDay: allDay, isDeclined: false, colour: colour)
        }
        let blue = CalendarColour(red: 0.2, green: 0.55, blue: 0.95)
        let green = CalendarColour(red: 0.3, green: 0.75, blue: 0.4)
        let purple = CalendarColour(red: 0.65, green: 0.45, blue: 0.9)
        let black = CalendarColour(red: 0, green: 0, blue: 0)

        let standup = event(text("Stand-up", "الاجتماع اليومي"), 10.5, 11, colour: blue)
        let review = event(text("Design review", "مراجعة التصميم"), 11, 11.5, colour: purple)
        let lunch = event(text("Lunch with Sam", "غداء مع سامي"), 13, 14, colour: green)
        let holiday = event(text("Team offsite", "يوم الفريق"), 0, 23.99, allDay: true, colour: green)
        let trip = event(text("Conference in Alexandria", "مؤتمر الإسكندرية"), -10, 14, colour: black)
        let late = event(text("Night release", "إطلاق ليلي"), 22, 27, colour: blue)
        let tomorrow = event(text("Dentist", "طبيب الأسنان"), 33, 34, colour: purple)
        let friday = event(text("Planning", "التخطيط"), 82, 83, colour: blue)
        let normal = [standup, review, lunch, tomorrow, friday]
        /// Tomorrow, with one of each kind of time that is not a plain range.
        let spans = [
            standup, event(text("Public holiday", "عطلة رسمية"), 24, 47.99, allDay: true, colour: green),
            event(text("Conference in Alexandria", "مؤتمر الإسكندرية"), 10, 38, colour: black),
            event(text("Night release", "إطلاق ليلي"), 46, 51, colour: blue),
        ]
        let long = event(
            text(
                "Quarterly planning with the whole product and engineering team",
                "التخطيط الفصلي مع فريق المنتج والهندسة بأكمله لمناقشة أهداف العام"),
            10.5, 12, colour: blue)
        let titles = [
            long, event("", 12, 13, colour: black),
            event(text("مراجعة الميزانية (نهائي)!", "Budget review (final)!"), 14, 15, colour: green),
        ]

        func module(
            _ events: [CalendarEvent] = [], access: CalendarAccess = .granted, at now: Date = SnapshotScene.date
        ) -> CalendarModule {
            let module = CalendarModule(
                context: context, store: FixtureStore(access: access), clock: { now }, calendar: { calendar },
                openCalendar: {}, openPrivacySettings: {}, ticks: false)
            if access == .granted { module.show(events) } else { module.refresh() }
            return module
        }
        func tab(_ module: CalendarModule, selectedDay: Int? = nil) -> AnyView {
            if let selectedDay {
                let date = today.addingTimeInterval(TimeInterval(selectedDay) * 86400)
                module.selection = AgendaDay.selection(of: date, calendar: calendar)
            }
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .calendar)
        }
        func card(_ module: CalendarModule, others: [any NotchModule] = []) -> AnyView {
            let features = others + [module]
            let home = HomeModule(context: context, features: features, fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home] + features, tab: .home)
        }
        let others: [any NotchModule] = [
            SampleModule(.music, homeCard: AnyView(SampleMusicCard(
                title: text("Night Drive", "ليالي القاهرة"), artist: text("Amber Fields", "عمر خيرت")))),
            SampleModule(.timer, homeCard: AnyView(SampleTimerCard(label: text("Focus", "تركيز"), seconds: 1472))),
        ]

        return [
            ("calendar-ask", tab(module(access: .notAsked))),
            ("calendar-denied", tab(module(access: .denied))),
            ("calendar-empty", tab(module())),
            ("calendar-done", tab(module([event(text("Early call", "مكالمة مبكرة"), 8, 9, colour: blue), tomorrow]))),
            ("calendar-normal", tab(module(normal))),
            ("calendar-other-day", tab(module(normal), selectedDay: 1)),
            ("calendar-empty-day", tab(module(normal), selectedDay: 2)),
            ("calendar-long-list", tab(module([holiday, trip, standup, review, lunch, late]))),
            ("calendar-spans", tab(module(spans), selectedDay: 1)),
            ("calendar-titles", tab(module(titles))),
            ("calendar-card-next", card(module([review]), others: others)),
            ("calendar-card-now", card(module([standup, review]))),
            ("calendar-card-hours", card(module([late]), others: others)),
            ("calendar-card-long", card(module([long]), others: others)),
            ("calendar-card-untitled", card(module([event("", 11, 12, colour: black)]))),
        ]
    }
}

/// Stands where the user's calendars would be. Snapshots never touch those.
private nonisolated struct FixtureStore: CalendarStore {
    let access: CalendarAccess

    func requestAccess() async {}
    func events(in window: DateInterval) async -> [CalendarEvent] { [] }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}
#endif
