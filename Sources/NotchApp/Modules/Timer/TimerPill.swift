import NotchCore
import SwiftUI

/// From each end of the pill to the symbol and to the digits.
private let pillEdge: CGFloat = 4

struct TimerPillSymbol: View {
    let module: TimerModule
    @Environment(\.theme) private var theme

    var body: some View {
        let isPaused = module.isPaused
        let isStopwatch = module.kind == .stopwatch
        let name = isStopwatch ? "stopwatch" : "timer"
        Image(systemName: isPaused ? "pause.fill" : name)
            .font(Theme.Fonts.icon)
            .foregroundStyle(isPaused ? theme.textSecondary : theme.tint(.orange))
            .accessibilityLabel(module.text(label(isStopwatch: isStopwatch, isPaused: isPaused)))
            .padding(.leading, pillEdge)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func label(isStopwatch: Bool, isPaused: Bool) -> String {
        if isStopwatch { return isPaused ? "pill.stopwatch.paused" : "pill.stopwatch.running" }
        return isPaused ? "pill.paused" : "pill.running"
    }
}

struct TimerPillTime: View {
    let module: TimerModule
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale

    var body: some View {
        TimerTicker(module: module) { now in
            let seconds = module.engine.wholeSeconds(now: now)
            let compact = module.kind == .stopwatch
                ? TimerText.compactElapsed(seconds, locale: locale) : TimerText.compact(seconds, locale: locale)
            Text(compact.isHours ? module.text("pill.hours", compact.text) : compact.text)
                .foregroundStyle(module.isPaused ? theme.textSecondary : theme.tint(.orange))
                // "h:mm" with an Arabic unit is a hair wider than the wing leaves.
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityLabel(TimerText.spoken(seconds, locale: locale))
                .accessibilityAddTraits(.updatesFrequently)
        }
        .padding(.trailing, pillEdge)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
