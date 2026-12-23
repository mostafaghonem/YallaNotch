import NotchCore
import SwiftUI

/// The mode, the time left and its share of the whole, and pause and reset. The card opens the tab;
/// its buttons lie over it, not inside it.
struct TimerHomeCard: View {
    let module: TimerModule
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale

    private static let width: CGFloat = 126

    var body: some View {
        TimerTicker(module: module) { now in
            let seconds = module.engine.wholeSeconds(now: now)
            // The stopwatch has no whole to take a share of.
            let share = module.engine.length == 0 ? 0 : min(1, Double(seconds) / Double(module.engine.length))
            ZStack(alignment: .bottomLeading) {
                openButton(seconds: seconds, share: share)
                controls.padding(Theme.Metrics.cardPadding)
            }
        }
    }

    private func openButton(seconds: Int, share: Double) -> some View {
        let isPaused = module.isPaused
        let percent = share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
        return Button {
            module.context.openTab(.timer)
        } label: {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(module.sessionName).font(Theme.Fonts.emphasis)
                        if isPaused {
                            Text(module.text("status.paused"))
                                .font(Theme.Fonts.detail)
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                    .lineLimit(1)
                    // "استراحة طويلة" and "متوقف مؤقتًا" together are wider than a narrow card.
                    .minimumScaleFactor(0.8)
                    Text(TimerText.clock(seconds, of: module.engine.length, locale: locale))
                        .font(Theme.Fonts.number)
                        .foregroundStyle(isPaused ? theme.textSecondary : theme.textPrimary)
                        .lineLimit(1)
                    bar(share: share, isPaused: isPaused)
                    Spacer(minLength: 0)
                    // Room for the buttons drawn over the card.
                    Color.clear.frame(height: Theme.Metrics.cardControlHeight)
                }
                .frame(minWidth: Self.width, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .buttonStyle(.notch(.card))
        .accessibilityLabel(
            isPaused
                ? module.context.l10n.joined([module.sessionName, module.text("status.paused")]) : module.sessionName)
        .accessibilityValue(
            module.context.l10n.joined(
                [TimerText.spoken(seconds, locale: locale), module.text("card.remaining", percent)]))
        .accessibilityHint(module.text("card.hint"))
    }

    /// How much of the session is left, emptying towards the leading side.
    private func bar(share: Double, isPaused: Bool) -> some View {
        Capsule()
            .fill(theme.textSecondary.opacity(0.25))
            .overlay(alignment: .leading) {
                GeometryReader { area in
                    Capsule()
                        .fill(isPaused ? theme.textSecondary : theme.accent)
                        .frame(width: max(4, area.size.width * share))
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
    }

    /// No accent here: on Home it marks only what is running, which is the bar above.
    private var controls: some View {
        let main = module.mainAction
        let size = Theme.Metrics.cardControlHeight
        return HStack(spacing: 6) {
            IconButton(symbol: main.symbol, label: main.title, size: size, action: main.run)
                .imageScale(.large)
            IconButton(
                symbol: "arrow.counterclockwise", label: module.text("action.reset"), size: size,
                action: module.reset)
                .foregroundStyle(theme.textSecondary)
        }
        // The symbol, not its wider target, lines up with the text above.
        .padding(.leading, -8)
    }
}
