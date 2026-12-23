import NotchCore
import SwiftUI

/// The next prayer on Home: a ring that empties as it comes nearer, the time left inside and the
/// prayer's time under it. The card opens the tab and is read out as one sentence.
struct PrayerHomeCard: View {
    let module: PrayerModule
    @Environment(\.theme) private var theme

    /// What the ring asks for. The card does not offer to shrink: in a narrower ring the units of
    /// ten hours would be under 11 pt.
    private static let side: CGFloat = 112
    private static let lineWidth: CGFloat = 7

    var body: some View {
        if let next = module.status.next {
            PrayerTicker(module: module, target: next.date) { countdown in
                counting(to: next, countdown)
            }
        } else {
            card(share: 0, colour: theme.tint(.green), sentence: module.text("ring.none"), time: nil) {
                VStack(spacing: 4) {
                    Image(systemName: "moon.stars")
                        .font(Theme.Fonts.title)
                    Text(module.text("ring.none"))
                        .font(Theme.Fonts.detail)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                }
                .foregroundStyle(theme.textSecondary)
            }
        }
    }

    private func counting(to next: PrayerMoment, _ countdown: PrayerCountdown) -> some View {
        let name = module.name(next.prayer)
        let time = module.time(next.date)
        // At the moment the words stand for, so that ring and figure agree.
        let share = module.status.share(at: next.date.addingTimeInterval(-Double(countdown.length))) ?? 0
        let colour = countdown.isNear ? theme.warning : theme.tint(.green)
        let sentence = module.context.l10n.joined(
            [module.text("countdown.spoken", name, module.spoken(countdown)), time])
        return card(share: share, colour: colour, sentence: sentence, time: time) {
            VStack(spacing: 0) {
                Text(name)
                    .font(Theme.Fonts.emphasis)
                Text(figure(countdown))
                    .font(figureFont(countdown.length))
                    .foregroundStyle(countdown.isNear ? theme.warning : theme.textPrimary)
            }
            .lineLimit(1)
        }
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func card(
        share: Double, colour: Color, sentence: String, time: String?, @ViewBuilder inside: () -> some View
    ) -> some View {
        let content = inside()
        return Button {
            module.context.openTab(.prayer)
        } label: {
            Card {
                VStack(spacing: 4) {
                    PrayerRing(share: share, colour: colour, lineWidth: Self.lineWidth)
                        .overlay { content.padding(.horizontal, Self.lineWidth + 3) }
                        .aspectRatio(1, contentMode: .fit)
                    if let time {
                        Text(time)
                            .font(Theme.Fonts.detail.monospacedDigit())
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(idealWidth: Self.side, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .buttonStyle(.notch(.card))
        .accessibilityLabel(sentence)
        .accessibilityHint(module.text("card.hint"))
    }

    /// Narrower or smaller, to clear the ring. Two digits of hours need the smaller size: a
    /// narrower width does nothing to Arabic digits.
    private func figureFont(_ seconds: Int) -> Font {
        if seconds >= 36_000 { return Theme.Fonts.numberNarrow }
        return seconds >= 3600 ? Theme.Fonts.number.width(.condensed) : Theme.Fonts.number
    }

    /// The words of the countdown, with the digits large and the units small, so that hours and
    /// minutes fit inside the ring.
    private func figure(_ countdown: PrayerCountdown) -> AttributedString {
        module.words(countdown).reduce(into: AttributedString()) { text, character in
            var piece = AttributedString(String(character))
            if !character.isNumber, character != ":" {
                piece.font = Theme.Fonts.detail
            }
            text += piece
        }
    }
}

/// A dim track and the part of it that is left. It starts at the top and empties clockwise in both
/// languages, as clocks run. It does not animate: it steps when the countdown's words change.
struct PrayerRing: View {
    let share: Double
    let colour: Color
    let lineWidth: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        let circle = Circle().inset(by: lineWidth / 2)
        ZStack {
            circle.stroke(theme.textSecondary.opacity(0.25), lineWidth: lineWidth)
            // A round end would leave a dot where nothing is left.
            if share > 0 {
                circle
                    .trim(from: 1 - share, to: 1)
                    .stroke(colour, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
