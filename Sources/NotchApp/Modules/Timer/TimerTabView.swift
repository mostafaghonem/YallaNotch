import NotchCore
import SwiftUI

/// Three rows on one card: the three kinds of timing and the actions; the time, large, with the
/// ruler beside it; and what the kind that is chosen can be set to.
struct TimerTabView: View {
    let module: TimerModule
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    private static let presets = [5, 10, 15, 25, 45, 60, 90]
    private static let headerHeight: CGFloat = 28
    private static let heroHeight: CGFloat = 60
    private static let footerHeight: CGFloat = 40
    /// Wide enough for "1:30:00", and the same for every length so that the ruler keeps its place.
    private static let timeWidth: CGFloat = 180
    private static let stepperWidth: CGFloat = 104

    private var engine: TimerEngine { module.engine }
    private var isIdle: Bool { engine.status == .idle }
    private var kind: TimerModule.Kind { module.kind }

    var body: some View {
        Card {
            VStack(spacing: 4) {
                header.frame(height: Self.headerHeight)
                hero.frame(height: Self.heroHeight)
                footer.frame(height: Self.footerHeight)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    // MARK: First row

    private var header: some View {
        // No wider, or the widest Pomodoro row cuts a tab's name in Arabic.
        HStack(spacing: 8) {
            kinds
            if kind == .pomodoro {
                cycle
                outcome
            }
            Spacer(minLength: 0)
            actions
        }
    }

    /// A timer under way disables the other two.
    private var kinds: some View {
        InnerTabs(
            items: TimerModule.Kind.allCases.map {
                .init(
                    id: $0, title: module.text($0.titleKey),
                    disabledHelp: isIdle || $0 == kind ? nil : module.text("mode.busy"))
            },
            selection: Binding(get: { kind }, set: { module.choose($0) }),
            label: module.text("mode.label"))
    }

    /// The phase, and the place in the cycle as marks that differ by shape: a finished session is a
    /// filled dot, the one under way a long ring, one to come a small ring.
    private var cycle: some View {
        HStack(spacing: 8) {
            Text(module.sessionName)
                .font(Theme.Fonts.emphasis)
                .foregroundStyle(theme.tint(.orange))
            HStack(spacing: 4) {
                ForEach(1...engine.pomodoro.sessionsBeforeLongBreak, id: \.self, content: mark)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(module.sessionName)
        .accessibilityValue(module.context.l10n.joined([
            module.text(
                "session.number", number(engine.focusNumber), number(engine.pomodoro.sessionsBeforeLongBreak)),
            module.text("session.done", number(engine.completedFocusCount)),
        ]))
    }

    @ViewBuilder
    private func mark(_ index: Int) -> some View {
        if index <= engine.completedFocusCount {
            Circle().fill(theme.tint(.orange)).frame(width: 7, height: 7)
        } else if index == engine.focusNumber {
            Capsule().strokeBorder(theme.tint(.orange), lineWidth: 1.5).frame(width: 16, height: 7)
        } else {
            Circle().strokeBorder(theme.textSecondary, lineWidth: 1.5).frame(width: 7, height: 7)
        }
    }

    /// Paused, or what has just finished.
    @ViewBuilder
    private var outcome: some View {
        if module.isPaused {
            Label(module.text("status.paused"), systemImage: "pause.fill")
                .font(Theme.Fonts.emphasis)
                .foregroundStyle(theme.textSecondary)
        } else if isIdle {
            finished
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

    private var actions: some View {
        let main = module.mainAction
        return HStack(spacing: 6) {
            IconButton(
                symbol: "arrow.counterclockwise", label: module.text("action.reset"), kind: .control,
                size: Self.headerHeight, action: module.reset)
                .disabled(isIdle && engine.lastFinish == nil)
            if kind == .pomodoro {
                IconButton(
                    symbol: "forward.end.fill", label: module.text("action.skip"), kind: .control,
                    size: Self.headerHeight
                ) {
                    module.perform { engine, _ in engine.skip() }
                }
            }
            Button(action: main.run) {
                Label(main.title, systemImage: main.symbol)
                    .font(Theme.Fonts.emphasis)
                    .padding(.horizontal, 14)
                    .frame(minWidth: 96, minHeight: Self.headerHeight)
            }
            .buttonStyle(.notch(.prominent))
        }
    }

    // MARK: Second row

    @ViewBuilder
    private var hero: some View {
        if kind == .stopwatch {
            stopwatch
        } else {
            HStack(spacing: 8) {
                TimerTicker(module: module) { now in
                    time(TimerText.clock(engine.wholeSeconds(now: now), of: engine.length, locale: locale))
                        .font(Theme.Fonts.clock)
                        .minimumScaleFactor(0.8)
                        .accessibilityLabel(module.text(isIdle ? "time.duration" : "time.remaining"))
                        .accessibilityValue(TimerText.spoken(engine.wholeSeconds(now: now), locale: locale))
                }
                .frame(width: Self.timeWidth, alignment: .leading)
                TimerTicker(module: module) { now in
                    TimerRulerView(module: module, seconds: TimeInterval(engine.wholeSeconds(now: now)))
                }
            }
        }
    }

    /// Hundredths only while it counts, and only while this view is on screen.
    @ViewBuilder
    private var stopwatch: some View {
        Group {
            if module.ticks, case .counting = engine.status {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { stopwatchTime(at: $0.date) }
            } else {
                stopwatchTime(at: module.now)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stopwatchTime(at now: Date) -> some View {
        time(TimerText.stopwatch(engine.elapsed(now: now), locale: locale))
            .font(Theme.Fonts.clockAlone)
            .accessibilityLabel(module.text("time.elapsed"))
            .accessibilityValue(TimerText.spoken(engine.wholeSeconds(now: now), locale: locale))
    }

    private func time(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(module.isPaused ? theme.textSecondary : theme.tint(.orange))
            .accessibilityElement()
            .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: Third row

    @ViewBuilder
    private var footer: some View {
        switch kind {
        case .timer:
            HStack(spacing: 8) {
                if isIdle {
                    presets
                    Spacer(minLength: 0)
                    finished
                } else {
                    status
                    Spacer(minLength: 0)
                }
            }
        case .pomodoro:
            // Far enough apart that one stepper's + is not taken for the next one's −. Any wider
            // and the widest row does not fit the card.
            HStack(spacing: 10) {
                ForEach(PomodoroSetting.shown, id: \.self, content: stepper)
                Spacer(minLength: 8)
                today
            }
        case .stopwatch:
            HStack(spacing: 8) {
                if let started = engine.startedAt {
                    detail(module.text("status.startedAt", clockTime(started)))
                }
                if module.isPaused {
                    Label(module.text("status.paused"), systemImage: "pause.fill")
                        .font(Theme.Fonts.emphasis)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var presets: some View {
        HStack(spacing: 6) {
            ForEach(Self.presets, id: \.self) { minutes in
                let isSelected = engine.countdownSeconds == minutes * 60
                Button {
                    module.perform { engine, _ in engine.setCountdown(minutes: minutes) }
                } label: {
                    Text(minutes, format: .number.locale(locale))
                        .font((isSelected ? Theme.Fonts.emphasis : Theme.Fonts.body).monospacedDigit())
                        .frame(width: 40, height: 26)
                }
                .buttonStyle(.notch(isSelected ? .selected : .control))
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

    @ViewBuilder
    private var status: some View {
        if case .running(let end) = engine.status {
            detail(module.text("status.endsAt", clockTime(end)))
        } else {
            Label(module.text("status.paused"), systemImage: "pause.fill")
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

    // MARK: Pomodoro

    /// One adjustable control to VoiceOver, two buttons to the pointer.
    private func stepper(_ setting: PomodoroSetting) -> some View {
        let caption = module.text(setting.captionKey)
        let value = module.value(of: setting)
        return VStack(spacing: 2) {
            Text(caption)
                .font(Theme.Fonts.detail)
                .foregroundStyle(theme.textSecondary)
            HStack(spacing: 2) {
                stepButton(setting, up: false, symbol: "minus", key: "action.less")
                Text(value)
                    .font(Theme.Fonts.emphasis.monospacedDigit())
                    .foregroundStyle(isIdle ? theme.tint(.orange) : theme.textSecondary)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                stepButton(setting, up: true, symbol: "plus", key: "action.more")
            }
        }
        // Its caption is the longest.
        .frame(width: setting == .sessions ? Self.stepperWidth + 20 : Self.stepperWidth)
        .disabled(!isIdle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(module.text(setting == .sessions ? "setting.sessions.spoken" : setting.captionKey))
        .accessibilityValue(value)
        .modifier(Adjustable(isOn: isIdle) { direction in
            module.perform { engine, _ in engine.step(setting, up: direction > 0) }
        })
    }

    private func stepButton(_ setting: PomodoroSetting, up: Bool, symbol: String, key: String) -> some View {
        IconButton(symbol: symbol, label: module.text(key), kind: .control, size: 24) {
            module.perform { engine, _ in engine.step(setting, up: up) }
        }
        .buttonRepeatBehavior(.enabled)
        .disabled(setting.next(after: engine.value(of: setting), up: up) == nil)
    }

    /// Looked at again each minute, so that a new day starts at zero while the tab is open.
    @ViewBuilder
    private var today: some View {
        if module.ticks {
            TimelineView(.everyMinute) { todayProgress(now: max($0.date, module.now)) }
        } else {
            todayProgress(now: module.now)
        }
    }

    private func todayProgress(now: Date) -> some View {
        let focus = engine.focusToday(now: now, calendar: calendar)
        let minutes = focus.seconds / 60
        let goal = engine.dailyGoalMinutes
        let isReached = goal > 0 && minutes >= goal
        let summary = module.context.l10n.joined(
            [module.minutes(minutes), module.text("today.sessions", focus.sessions)])
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(module.text("today.title"))
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
                if isReached {
                    Image(systemName: "checkmark.circle.fill")
                        .font(Theme.Fonts.detail)
                        .foregroundStyle(theme.positive)
                }
            }
            Text(summary)
                .font(Theme.Fonts.emphasis.monospacedDigit())
                .minimumScaleFactor(0.85)
            // Holds its height without a goal, so that nothing moves as the goal is stepped.
            Capsule()
                .fill(theme.control)
                .overlay(alignment: .leading) {
                    GeometryReader { area in
                        Capsule()
                            .fill(theme.tint(.orange))
                            .frame(width: minutes == 0 ? 0 : max(5, area.size.width * min(1, Double(minutes) / Double(max(1, goal)))))
                    }
                }
                .frame(height: 5)
                .opacity(goal > 0 ? 1 : 0)
        }
        .frame(width: 168, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(module.text("today.title"))
        .accessibilityValue(isReached ? module.context.l10n.joined([summary, module.text("today.reached")]) : summary)
    }

    private func number(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }
}

extension PomodoroSetting {
    /// In the order the tab shows them.
    static let shown: [PomodoroSetting] = [.shortBreak, .longBreak, .sessions, .focus, .dailyGoal]

    var captionKey: String {
        switch self {
        case .shortBreak: "setting.shortBreak"
        case .longBreak: "setting.longBreak"
        case .sessions: "setting.sessions"
        case .focus: "setting.focus"
        case .dailyGoal: "setting.dailyGoal"
        }
    }
}
