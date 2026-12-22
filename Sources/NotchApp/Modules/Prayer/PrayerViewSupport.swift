import NotchCore
import SwiftUI

extension PrayerModule {
    func text(_ key: String, _ args: CVarArg...) -> String {
        // The strings here take one or two arguments.
        switch args.count {
        case 0: context.l10n(key, table: "Prayer")
        case 1: context.l10n(key, table: "Prayer", args[0])
        default: context.l10n(key, table: "Prayer", args[0], args[1])
        }
    }

    func name(_ prayer: Prayer) -> String {
        text("name.\(prayer.rawValue)")
    }

    var cityName: String {
        context.l10n("city.\(city.id)", table: "Cities")
    }

    /// The clock time in the city's own zone.
    func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: context.l10n.locale, timeZone: city.timeZone).hour().minute())
    }

    func words(_ countdown: PrayerCountdown) -> String {
        let locale = context.l10n.locale
        switch countdown {
        case .hours(let hours, let minutes):
            // Two digits of minutes, so that the width holds from one minute to the next.
            return text(
                "countdown.hours", hours.formatted(.number.locale(locale)),
                minutes.formatted(.number.precision(.integerLength(2)).locale(locale)))
        case .seconds(let seconds):
            return TimerText.clock(seconds, of: seconds, locale: locale)
        }
    }

    func spoken(_ countdown: PrayerCountdown) -> String {
        TimerText.spoken(countdown.length, locale: context.l10n.locale)
    }
}

/// Gives its content the countdown to `target`, again each time its words change. A view that is
/// not on screen has no timeline, so seconds tick only while they can be seen.
struct PrayerTicker<Content: View>: View {
    let module: PrayerModule
    let target: Date
    @ViewBuilder let content: (PrayerCountdown) -> Content

    var body: some View {
        if module.ticks {
            TimelineView(Changes(target: target)) {
                content(PrayerCountdown(until: target, from: $0.date))
            }
            .id(Run(target: target, clockChanges: module.clockChanges))
        } else {
            content(PrayerCountdown(until: target, from: module.now))
        }
    }

    /// A new target or a jump of the clock starts the schedule again.
    private struct Run: Hashable {
        let target: Date
        let clockChanges: Int
    }

    private nonisolated struct Changes: TimelineSchedule {
        let target: Date

        func entries(from start: Date, mode: TimelineScheduleMode) -> UnfoldFirstSequence<Date> {
            sequence(first: start) { PrayerCountdown.nextChange(after: $0, until: target) }
        }
    }
}
