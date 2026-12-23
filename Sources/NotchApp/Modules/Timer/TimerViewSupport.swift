import NotchCore
import SwiftUI

/// Gives its content the current moment, once a second on the second of the end date, and only
/// while a timer runs. A view that is not on screen has no timeline.
struct TimerTicker<Content: View>: View {
    let module: TimerModule
    @ViewBuilder let content: (Date) -> Content

    var body: some View {
        if module.ticks, let from {
            TimelineView(.periodic(from: from, by: 1)) {
                content($0.date)
            }
        } else {
            content(module.now)
        }
    }

    /// The moment the seconds are counted from, while they are moving.
    private var from: Date? {
        switch module.engine.status {
        case .running(let end): end.addingTimeInterval(-TimeInterval(module.engine.length))
        case .counting(let since): since
        case .idle, .paused, .held: nil
        }
    }
}

extension TimerModule {
    /// The three inner tabs.
    enum Kind: String, CaseIterable {
        case timer, pomodoro, stopwatch

        var titleKey: String {
            switch self {
            case .timer: "mode.countdown"
            case .pomodoro: "mode.pomodoro"
            case .stopwatch: "mode.stopwatch"
            }
        }
    }

    var kind: Kind {
        switch engine.mode {
        case .countdown: .timer
        case .pomodoro: .pomodoro
        case .stopwatch: .stopwatch
        }
    }

    /// Only while nothing is under way; the engine sees to that.
    func choose(_ kind: Kind) {
        guard kind != self.kind else { return }
        perform { engine, _ in
            switch kind {
            case .timer: engine.select(.countdown(seconds: engine.countdownSeconds))
            case .pomodoro: engine.select(.pomodoro(engine.pomodoro))
            case .stopwatch: engine.select(.stopwatch)
            }
        }
    }

    func minutes(_ value: Int) -> String {
        text("minutes.short", value.formatted(.number.locale(context.l10n.locale)))
    }

    /// A Pomodoro setting as the stepper writes it.
    func value(of setting: PomodoroSetting) -> String {
        let value = engine.value(of: setting)
        if setting == .sessions { return value.formatted(.number.locale(context.l10n.locale)) }
        return value == 0 ? text("setting.noGoal") : minutes(value)
    }

    func text(_ key: String, _ args: CVarArg...) -> String {
        // The strings here take one or two arguments.
        switch args.count {
        case 0: context.l10n(key, table: "Timer")
        case 1: context.l10n(key, table: "Timer", args[0])
        default: context.l10n(key, table: "Timer", args[0], args[1])
        }
    }

    var sessionName: String {
        text("session.\(engine.session.rawValue)")
    }

    var isPaused: Bool {
        switch engine.status {
        case .paused, .held: true
        case .idle, .running, .counting: false
        }
    }

    /// The one main action: pause, resume, or start whatever comes next.
    var mainAction: (title: String, symbol: String, run: () -> Void) {
        switch engine.status {
        case .running, .counting:
            (text("action.pause"), "pause.fill", { self.perform { $0.pause(now: $1) } })
        case .paused, .held:
            (text("action.resume"), "play.fill", { self.perform { $0.resume(now: $1) } })
        case .idle:
            (text("action.start"), "play.fill", { self.perform { $0.start(now: $1) } })
        }
    }

    func reset() {
        perform { engine, _ in engine.reset() }
    }
}
