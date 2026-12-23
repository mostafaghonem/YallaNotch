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
            (startTitle, "play.fill", { self.perform { $0.start(now: $1) } })
        }
    }

    private var startTitle: String {
        switch engine.session {
        case .countdown, .stopwatch: text("action.start")
        case .focus: text("action.startFocus")
        case .shortBreak: text("action.startShortBreak")
        case .longBreak: text("action.startLongBreak")
        }
    }

    func reset() {
        perform { engine, _ in engine.reset() }
    }
}
