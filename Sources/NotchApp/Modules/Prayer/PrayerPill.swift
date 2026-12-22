import NotchCore
import SwiftUI

/// From each end of the pill to the name and to the digits.
private let pillEdge: CGFloat = 4

struct PrayerPillName: View {
    let module: PrayerModule
    let next: PrayerMoment
    @Environment(\.theme) private var theme

    var body: some View {
        Text(module.name(next.prayer))
            .foregroundStyle(theme.textSecondary)
            .lineLimit(1)
            // "Maghrib" is a little wider than the wing.
            .minimumScaleFactor(0.75)
            .padding(.leading, pillEdge)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// As narrow as the timer's: hours and minutes from an hour, then minutes and seconds.
struct PrayerPillTime: View {
    let module: PrayerModule
    let next: PrayerMoment
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale

    var body: some View {
        PrayerTicker(module: module, target: next.date) { countdown in
            let compact = TimerText.compact(countdown.length, locale: locale)
            Text(compact.isHours ? module.text("pill.hours", compact.text) : compact.text)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityLabel(module.text("pill.label", module.spoken(countdown)))
                .accessibilityAddTraits(.updatesFrequently)
        }
        .padding(.trailing, pillEdge)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
