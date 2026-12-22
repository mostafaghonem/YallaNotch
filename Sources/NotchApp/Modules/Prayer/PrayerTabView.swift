import NotchCore
import SwiftUI

/// The countdown to the next prayer, then the day's six times in a row. The next one is marked by
/// a word, a heavier weight and a fill; past times and sunrise are quieter.
struct PrayerTabView: View {
    let module: PrayerModule
    @Environment(\.theme) private var theme

    private static let countdownWidth: CGFloat = 184

    var body: some View {
        Group {
            if let rows = module.status.rows, let next = module.status.next {
                HStack(spacing: 10) {
                    countdown(to: next)
                        .frame(width: Self.countdownWidth, alignment: .leading)
                    HStack(spacing: 2) {
                        ForEach(rows, id: \.moment.prayer, content: column)
                    }
                }
            } else {
                noTimes
            }
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    private func countdown(to next: PrayerMoment) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            PrayerTicker(module: module, target: next.date) { countdown in
                VStack(alignment: .leading, spacing: 0) {
                    Text(module.text("countdown.title", module.name(next.prayer)))
                        .font(Theme.Fonts.emphasis)
                        .foregroundStyle(theme.textSecondary)
                    Text(module.words(countdown))
                        .font(Theme.Fonts.number)
                        .foregroundStyle(theme.textPrimary)
                        .minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(module.text("countdown.label", module.name(next.prayer)))
                .accessibilityValue(module.spoken(countdown))
                .accessibilityAddTraits(.updatesFrequently)
            }
            place
        }
        .lineLimit(1)
        // Below, without moving anything: it comes and goes with the sound.
        .overlay(alignment: .bottomLeading) {
            if module.player.isPlaying {
                // Its own height and a little more, under the city.
                stopButton.offset(y: 28)
            }
        }
    }

    /// The city, and that these are its times when the Mac's clock says otherwise.
    private var place: some View {
        Text(module.isElsewhere ? module.text("place.elsewhere", module.cityName) : module.cityName)
            .font(Theme.Fonts.detail)
            .foregroundStyle(theme.textSecondary)
            .minimumScaleFactor(0.85)
    }

    private var stopButton: some View {
        Button {
            module.player.stop()
        } label: {
            Label(module.text("sound.stop"), systemImage: "stop.fill")
                .font(Theme.Fonts.detailEmphasis)
                .padding(.horizontal, 10)
                .frame(height: 24)
        }
        .buttonStyle(.notch(.selected))
    }

    private func column(_ row: PrayerStatus.Row) -> some View {
        let prayer = row.moment.prayer
        let isQuiet = row.isPast || !prayer.isPrayer
        let colour = row.isNext || !isQuiet ? theme.textPrimary : theme.textSecondary
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        let marker = row.isNext ? module.text(row.isTomorrow ? "row.tomorrow" : "row.next") : nil
        return VStack(spacing: 4) {
            Text(module.name(prayer))
                .font(row.isNext ? Theme.Fonts.emphasis : prayer.isPrayer ? Theme.Fonts.body : Theme.Fonts.detail)
            Text(module.time(row.moment.date))
                .font((row.isNext ? Theme.Fonts.emphasis : Theme.Fonts.detail).monospacedDigit())
            // Keeps its line when empty, so that the columns stay level.
            Text(marker ?? " ")
                .font(Theme.Fonts.detailEmphasis)
                .foregroundStyle(theme.accent)
        }
        .foregroundStyle(colour)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity)
        .frame(height: 76)
        .background(row.isNext ? theme.selection : .clear, in: shape)
        .overlay {
            if row.isNext, let ring = theme.selectionStroke {
                shape.strokeBorder(ring, lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(module.name(prayer))
        .accessibilityValue(module.context.l10n.joined([module.time(row.moment.date), marker].compactMap(\.self)))
    }

    private var noTimes: some View {
        VStack(spacing: 6) {
            Text(module.text("none.title", module.cityName))
                .font(Theme.Fonts.title)
            Text(module.text("none.detail"))
                .font(Theme.Fonts.body)
                .foregroundStyle(theme.textSecondary)
            if module.player.isPlaying { stopButton }
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .contain)
    }
}
