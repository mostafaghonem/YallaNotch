import NotchCore
import SwiftUI

/// Two rows on three columns. The time is in the middle, with the mode before it and the one main
/// action after it; below are the session, the presets or state, and the lesser actions. Every cell
/// keeps its place whether it is filled or not.
struct TimerTabView: View {
    let module: TimerModule
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    private static let presets = [5, 10, 15, 25, 45]
    private static let sideWidth: CGFloat = 160
    /// The two rows together: wider, and the sides would drift from the time.
    private static let rowsWidth: CGFloat = 680
    private static let timeWidth: CGFloat = 236
    private static let heroHeight: CGFloat = 88
    private static let rowHeight: CGFloat = 28

    private var engine: TimerEngine { module.engine }
    private var isIdle: Bool { engine.status == .idle }
    private var isCountdown: Bool { engine.session == .countdown }
    private var canSetDuration: Bool { isCountdown && isIdle }

    var body: some View {
        VStack(spacing: 16) {
            row(height: Self.heroHeight) {
                mode
            } middle: {
                time
            } trailing: {
                mainButton
            }
            row(height: Self.rowHeight) {
                session
            } middle: {
                if canSetDuration { presets } else { status }
            } trailing: {
                lesserActions
            }
        }
        .lineLimit(1)
        .frame(width: Self.rowsWidth)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    private func row(
        height: CGFloat, @ViewBuilder leading: () -> some View, @ViewBuilder middle: () -> some View,
        @ViewBuilder trailing: () -> some View
    ) -> some View {
        HStack(spacing: 0) {
            side(.leading, leading)
            middle().frame(maxWidth: .infinity)
            side(.trailing, trailing)
        }
        .frame(height: height)
    }

    /// Holds its width when it has nothing to show, so that the middle stays in the middle.
    private func side(_ alignment: Alignment, @ViewBuilder _ content: () -> some View) -> some View {
        ZStack(alignment: alignment) {
            Color.clear
            content()
        }
        .frame(width: Self.sideWidth)
    }

    // MARK: Mode

    /// The switch while nothing is under way. After that only the name: a timer is not thrown
    /// away by a stray click, and reset brings the switch back.
    @ViewBuilder
    private var mode: some View {
        if isIdle {
            HStack(spacing: 2) {
                modeButton("mode.countdown", isSelected: isCountdown) {
                    module.perform { engine, _ in engine.select(.countdown(seconds: engine.countdownSeconds)) }
                }
                modeButton("mode.pomodoro", isSelected: !isCountdown) {
                    module.perform { engine, _ in engine.select(.pomodoro(engine.pomodoro)) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(module.text("mode.label"))
        } else {
            Text(module.text(isCountdown ? "mode.countdown" : "mode.pomodoro"))
                .font(Theme.Fonts.emphasis)
                .foregroundStyle(theme.textSecondary)
                // Where the selected button's name was.
                .padding(.horizontal, 10)
        }
    }

    private func modeButton(_ key: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(module.text(key))
                .font(isSelected ? Theme.Fonts.emphasis : Theme.Fonts.body)
                .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                .padding(.horizontal, 10)
                .frame(height: 26)
        }
        .buttonStyle(.notch(isSelected ? .selected : .plain))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Time

    private var time: some View {
        HStack(spacing: 8) {
            stepper(symbol: "minus", key: "action.shorter", by: -1)
            TimerTicker(module: module) { now in
                timeText(seconds: engine.wholeSeconds(now: now))
            }
            .frame(width: Self.timeWidth)
            stepper(symbol: "plus", key: "action.longer", by: 1)
        }
    }

    private func timeText(seconds: Int) -> some View {
        Text(TimerText.clock(seconds, of: engine.length, locale: locale))
            .font(Theme.Fonts.clockAlone)
            .foregroundStyle(module.isPaused ? theme.textSecondary : theme.textPrimary)
            .fixedSize()
            .accessibilityElement()
            .accessibilityLabel(module.text(isIdle ? "time.duration" : "time.remaining"))
            .accessibilityValue(TimerText.spoken(seconds, locale: locale))
            .accessibilityAddTraits(.updatesFrequently)
            .modifier(Adjustable(isOn: canSetDuration, step: step))
    }

    /// Hidden, not removed, when the duration cannot be changed, so that the time never moves.
    private func stepper(symbol: String, key: String, by minutes: Int) -> some View {
        let isShown = canSetDuration
        let range = TimerEngine.countdownMinutes
        let next = engine.countdownSeconds / 60 + minutes
        return IconButton(symbol: symbol, label: module.text(key), kind: .selected, size: 28) {
            step(minutes)
        }
        .buttonRepeatBehavior(.enabled)
        // Disabled too, or the keyboard could still press a button that cannot be seen.
        .disabled(!isShown || !range.contains(next))
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
    }

    private func step(_ minutes: Int) {
        // Choosing a duration chooses the countdown, so never from Pomodoro.
        guard canSetDuration else { return }
        module.perform { engine, _ in engine.setCountdown(minutes: engine.countdownSeconds / 60 + minutes) }
    }

    // MARK: Second row

    private var presets: some View {
        HStack(spacing: 4) {
            ForEach(Self.presets, id: \.self) { minutes in
                let isSelected = engine.countdownSeconds == minutes * 60
                Button {
                    module.perform { engine, _ in engine.setCountdown(minutes: minutes) }
                } label: {
                    Text(minutes, format: .number.locale(locale))
                        .font(isSelected ? Theme.Fonts.emphasis.monospacedDigit() : Theme.Fonts.body.monospacedDigit())
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .frame(width: 34, height: 24)
                }
                .buttonStyle(.notch(isSelected ? .selected : .plain))
                .accessibilityLabel(TimerText.spoken(minutes * 60, locale: locale))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Text(module.text("presets.unit"))
                .font(Theme.Fonts.detail)
                .foregroundStyle(theme.textSecondary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(module.text("presets.label"))
    }

    /// What the time is doing: paused, ending at, the Pomodoro phase, or what has just finished.
    @ViewBuilder
    private var status: some View {
        HStack(spacing: 6) {
            if !isCountdown && !(isIdle && engine.lastFinish != nil) {
                Text(module.sessionName).font(Theme.Fonts.emphasis)
            }
            switch engine.status {
            case .running(let end):
                detail(module.text("status.endsAt", clockTime(end)))
            case .paused:
                Label(module.text("status.paused"), systemImage: "pause.fill")
                    .font(Theme.Fonts.emphasis)
            case .idle:
                if engine.lastFinish != nil { finished }
            case .counting, .held:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private var finished: some View {
        if let session = engine.lastFinish {
            Label {
                Text(module.text("finished.\(session.rawValue)"))
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.positive)
            }
            .font(Theme.Fonts.emphasis)
        }
    }

    private func detail(_ text: String) -> some View {
        Text(text)
            .font(Theme.Fonts.body.monospacedDigit())
            .foregroundStyle(theme.textSecondary)
    }

    private func clockTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).hour().minute())
    }

    /// For Pomodoro, the place in the cycle: in words, and as marks that differ by shape. For a
    /// countdown that ran out, that it did, as the presets have the middle.
    @ViewBuilder
    private var session: some View {
        if isCountdown {
            if isIdle { finished }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(1...engine.pomodoro.sessionsBeforeLongBreak, id: \.self, content: mark)
                }
                Text(module.text(
                    "session.number", number(engine.focusNumber), number(engine.pomodoro.sessionsBeforeLongBreak)))
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Done is a filled dot, the one under way a long bar, one to come a ring.
    @ViewBuilder
    private func mark(_ index: Int) -> some View {
        if index <= engine.completedFocusCount {
            Circle().fill(theme.textPrimary).frame(width: 7, height: 7)
        } else if index == engine.focusNumber {
            Capsule().fill(theme.textPrimary).frame(width: 17, height: 7)
        } else {
            Circle().strokeBorder(theme.textSecondary, lineWidth: 1.5).frame(width: 7, height: 7)
        }
    }

    private func number(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }

    // MARK: Actions

    private var mainButton: some View {
        let main = module.mainAction
        return Button(action: main.run) {
            Label(main.title, systemImage: main.symbol)
                .font(Theme.Fonts.emphasis)
                .padding(.horizontal, 14)
                .frame(minWidth: 108, minHeight: 34)
        }
        .buttonStyle(.notch(.prominent))
    }

    private var lesserActions: some View {
        HStack(spacing: 6) {
            if !isIdle {
                IconButton(
                    symbol: "arrow.counterclockwise", label: module.text("action.reset"), kind: .selected,
                    size: Self.rowHeight, action: module.reset)
            }
            if !isCountdown {
                IconButton(
                    symbol: "forward.end.fill", label: module.text("action.skip"), kind: .selected,
                    size: Self.rowHeight
                ) {
                    module.perform { engine, _ in engine.skip() }
                }
            }
        }
    }
}

/// VoiceOver changes the duration a minute at a time, where it can be changed.
private struct Adjustable: ViewModifier {
    let isOn: Bool
    let step: (Int) -> Void

    func body(content: Content) -> some View {
        if isOn {
            content.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }
        } else {
            content
        }
    }
}
