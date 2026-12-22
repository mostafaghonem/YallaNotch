import SwiftUI

/// Time, date and a module's note, straight on the surface. Alone it is larger and centred under the
/// notch. The note never widens the clock, so it cannot cost a card its room.
struct HomeClock: View {
    let fixedDate: Date?
    /// A view one line high.
    let note: AnyView?
    let isAlone: Bool
    /// The date in short, for a row with no room to spare.
    var isCompact = false
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        TimelineView(.everyMinute) { context in
            let date = fixedDate ?? context.date
            VStack(spacing: 0) {
                Text(time(of: date))
                    .font(isAlone ? Theme.Fonts.clockAlone : Theme.Fonts.clock)
                    .foregroundStyle(theme.textPrimary)
                Text(shownDate(date))
                    .font(isAlone ? Theme.Fonts.title : Theme.Fonts.emphasis)
                    .foregroundStyle(theme.textSecondary)
                    // In full, however it is shown.
                    .accessibilityLabel(fullDate(date))
                if note != nil {
                    // Keeps the note's line. A space is narrower than any time or date.
                    Text(verbatim: " ")
                        .font(noteFont)
                        .hidden()
                }
            }
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .combine)
            // Over the finished stack, so it is proposed the clock's width. Alone there is room
            // for all of the surface.
            .overlay(alignment: .bottom) {
                if let note {
                    note
                        .font(noteFont)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .frame(width: isAlone ? Self.widestNote : nil)
                }
            }
        }
    }

    private static let widestNote = Theme.Metrics.contentSize.width - 2 * Theme.Metrics.contentInset

    private var noteFont: Font {
        isAlone ? Theme.Fonts.emphasis : Theme.Fonts.detailEmphasis
    }

    private var format: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
    }

    private func fullDate(_ date: Date) -> String {
        date.formatted(format.weekday(.wide).day().month(.wide))
    }

    private func shownDate(_ date: Date) -> String {
        // Arabic has no shorter day name that reads as one: without "ال" it is not the day.
        isCompact && locale.language.languageCode != .arabic
            ? date.formatted(format.weekday(.abbreviated).day().month(.abbreviated)) : fullDate(date)
    }

    /// The hour and minute, with AM or PM small beside them where the locale has them.
    private func time(of date: Date) -> AttributedString {
        var text = date.formatted(format.hour().minute().attributedStyle)
        for run in text.runs where run.dateField == .amPM {
            text[run.range].font = Theme.Fonts.clockPeriod
            text[run.range].foregroundColor = theme.textSecondary
        }
        return text
    }
}
