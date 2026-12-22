import SwiftUI

/// Time and date, straight on the surface. Alone it is larger and centred under the notch.
struct HomeClock: View {
    let fixedDate: Date?
    let isAlone: Bool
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
                Text(date.formatted(format.weekday(.wide).day().month(.wide)))
                    .font(isAlone ? Theme.Fonts.title : Theme.Fonts.emphasis)
                    .foregroundStyle(theme.textSecondary)
            }
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }

    private var format: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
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
