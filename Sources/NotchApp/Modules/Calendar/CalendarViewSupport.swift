import NotchCore
import SwiftUI

extension CalendarModule {
    func text(_ key: String, _ args: CVarArg...) -> String {
        // The strings here take one or two arguments.
        switch args.count {
        case 0: context.l10n(key, table: "Calendar")
        case 1: context.l10n(key, table: "Calendar", args[0])
        default: context.l10n(key, table: "Calendar", args[0], args[1])
        }
    }

    /// Dates and times in the app's language, the user's calendar and its time zone.
    var format: Date.FormatStyle {
        let calendar = calendar
        return Date.FormatStyle(locale: context.l10n.locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    /// One line, or a placeholder. Isolated, so that a title in the other direction keeps its
    /// punctuation where it belongs.
    func title(of event: CalendarEvent) -> String {
        let line = event.title.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? text("event.untitled") : "\u{2068}\(line)\u{2069}"
    }

    func time(of item: AgendaItem) -> String {
        let clock = format.hour().minute()
        let start = item.event.start.formatted(clock)
        let end = item.event.end.formatted(clock)
        return switch item.span {
        case .allDay: text("time.allDay")
        case .range: text("time.range", start, end)
        case .from: text("time.from", start)
        case .until: text("time.until", end)
        }
    }

    /// "now", "in 18 min", "in 2 hr 5 min".
    func wait(until start: Date, from now: Date) -> String {
        let total = Agenda.minutes(until: start, from: now)
        guard total > 0 else { return text("card.now") }
        let hours = total / 60
        let minutes = total % 60
        let amount =
            if hours == 0 {
                text("duration.minutes", minutes)
            } else if minutes == 0 {
                text("duration.hours", hours)
            } else {
                text("duration.both", text("duration.hours", hours), text("duration.minutes", minutes))
            }
        return text("card.in", amount)
    }
}

/// The calendar's own colour, the one colour that does not come from the theme. It never carries
/// text, and its ring keeps a black or white calendar visible.
struct CalendarMark: View {
    let colour: CalendarColour
    @Environment(\.theme) private var theme

    var body: some View {
        Circle()
            .fill(Color(.sRGB, red: colour.red, green: colour.green, blue: colour.blue))
            .overlay(Circle().strokeBorder(theme.textSecondary.opacity(0.6), lineWidth: 1))
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}
