#if DEBUG
import NotchCore
import SwiftUI

extension TimerModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        /// A module on a clock that only `after` moves, which plays nothing and keeps nothing.
        func module(_ context: ModuleContext, _ setUp: (TimerModule, (TimeInterval) -> Void) -> Void) -> TimerModule {
            var now = SnapshotScene.date
            let module = TimerModule(
                context: context, defaults: ForgetfulDefaults(), clock: { now }, playSound: {}, ticks: false)
            setUp(module) { now += $0 }
            return module
        }
        func countdown(minutes: Int, after elapsed: TimeInterval? = nil, paused: Bool = false) -> TimerModule {
            module(context) { module, wait in
                module.perform { engine, _ in engine.setCountdown(minutes: minutes) }
                guard let elapsed else { return }
                module.perform { $0.start(now: $1) }
                wait(elapsed)
                if paused { module.perform { $0.pause(now: $1) } }
                module.finishIfDue()
            }
        }
        /// Pomodoro, `skipped` sessions into the cycle.
        func pomodoro(skipped: Int, after elapsed: TimeInterval? = nil, paused: Bool = false) -> TimerModule {
            module(context) { module, wait in
                module.perform { engine, _ in
                    engine.select(.pomodoro(PomodoroConfig()))
                    for _ in 0..<skipped { engine.skip() }
                }
                guard let elapsed else { return }
                module.perform { $0.start(now: $1) }
                wait(elapsed)
                if paused { module.perform { $0.pause(now: $1) } }
                module.finishIfDue()
            }
        }
        /// The stopwatch, `elapsed` after its start. Idle with none.
        func stopwatch(after elapsed: TimeInterval? = nil, paused: Bool = false) -> TimerModule {
            module(context) { module, wait in
                module.choose(.stopwatch)
                guard let elapsed else { return }
                module.perform { $0.start(now: $1) }
                wait(elapsed)
                if paused { module.perform { $0.pause(now: $1) } }
            }
        }
        /// Pomodoro after `sessions` of focus today, with the goal stepped `goalSteps` times.
        func goal(sessions: Int, goalSteps: Int = 0) -> TimerModule {
            module(context) { module, wait in
                module.choose(.pomodoro)
                for _ in 0..<abs(goalSteps) {
                    module.perform { engine, _ in engine.step(.dailyGoal, up: goalSteps > 0) }
                }
                for _ in 0..<sessions {
                    module.perform { $0.start(now: $1) }
                    wait(TimeInterval(module.engine.length))
                    module.finishIfDue()
                    module.perform { engine, _ in engine.skip() }
                }
            }
        }
        /// Every value at its widest, after a long break that ran out.
        func widest() -> TimerModule {
            module(context) { module, wait in
                module.choose(.pomodoro)
                for setting in PomodoroSetting.allCases {
                    for _ in 0..<130 { module.perform { engine, _ in engine.step(setting, up: true) } }
                }
                for _ in 0..<23 { module.perform { engine, _ in engine.skip() } }
                module.perform { $0.start(now: $1) }
                wait(TimeInterval(module.engine.length))
                module.finishIfDue()
            }
        }
        func contrast(_ view: AnyView) -> AnyView {
            AnyView(view.environment(\.forcedAccessibility, ForcedAccessibility(increasedContrast: true)))
        }
        func tab(_ timer: TimerModule) -> AnyView {
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, timer], tab: .timer)
        }
        func card(_ timer: TimerModule) -> AnyView {
            let home = HomeModule(context: context, features: [timer], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, timer], tab: .home)
        }
        func pill(_ timer: TimerModule) -> AnyView {
            SnapshotScene.closed(context: context, modules: [timer])
        }
        /// The alert the module itself posts when a session runs out.
        func alert(skipped: Int?) -> AnyView {
            var posted: NotchAlert?
            let catching = ModuleContext(
                settings: context.settings, l10n: context.l10n, postAlert: { posted = $0 },
                retractAlert: context.retractAlert, openTab: context.openTab, setPinned: context.setPinned)
            _ = module(catching) { module, wait in
                if let skipped {
                    module.perform { engine, _ in
                        engine.select(.pomodoro(PomodoroConfig()))
                        for _ in 0..<skipped { engine.skip() }
                    }
                }
                module.perform { $0.start(now: $1) }
                wait(TimeInterval(module.engine.length))
                module.finishIfDue()
            }
            return SnapshotScene.closed(context: context, alert: posted)
        }

        return [
            ("timer-idle", tab(countdown(minutes: 25))),
            ("timer-idle-180", tab(countdown(minutes: 180))),
            ("timer-running", tab(countdown(minutes: 25, after: 28))),
            ("timer-running-long", tab(countdown(minutes: 90, after: 1))),
            ("timer-idle-90", tab(countdown(minutes: 90))),
            ("stopwatch-idle", tab(stopwatch())),
            ("stopwatch-running", tab(stopwatch(after: 754.56))),
            ("stopwatch-paused", tab(stopwatch(after: 59.3, paused: true))),
            ("stopwatch-hours", tab(stopwatch(after: 5_025.07))),
            ("stopwatch-limit", tab(stopwatch(after: 500_000))),
            ("pomodoro-paused", tab(pomodoro(skipped: 0, after: 408, paused: true))),
            ("pomodoro-goal-half", tab(goal(sessions: 2, goalSteps: -1))),
            ("pomodoro-goal-reached", tab(goal(sessions: 5))),
            ("pomodoro-goal-none", tab(goal(sessions: 1, goalSteps: -4))),
            ("pomodoro-widest", tab(widest())),
            ("contrast-timer-idle", contrast(tab(countdown(minutes: 25)))),
            ("contrast-pomodoro-goal", contrast(tab(goal(sessions: 2)))),
            ("contrast-stopwatch-paused", contrast(tab(stopwatch(after: 59.3, paused: true)))),
            ("timer-paused", tab(countdown(minutes: 10, after: 1, paused: true))),
            ("timer-finished", tab(countdown(minutes: 5, after: 400))),
            ("pomodoro-first", tab(pomodoro(skipped: 0))),
            ("pomodoro-focus", tab(pomodoro(skipped: 4, after: 408))),
            ("pomodoro-break-next", tab(pomodoro(skipped: 2, after: 1600))),
            ("pomodoro-long-break", tab(pomodoro(skipped: 7, after: 60))),
            ("pomodoro-long-next", tab(pomodoro(skipped: 6, after: 1600))),
            ("timer-card", card(countdown(minutes: 25, after: 408))),
            ("timer-card-paused", card(countdown(minutes: 90, after: 1200, paused: true))),
            ("timer-card-break", card(pomodoro(skipped: 7, after: 60))),
            ("timer-card-long-text", card(pomodoro(skipped: 7, after: 60, paused: true))),
            ("stopwatch-card", card(stopwatch(after: 754))),
            ("stopwatch-card-hours", card(stopwatch(after: 5_025, paused: true))),
            ("stopwatch-pill", pill(stopwatch(after: 754))),
            ("stopwatch-pill-paused", pill(stopwatch(after: 754, paused: true))),
            ("stopwatch-pill-hours", pill(stopwatch(after: 5_025))),
            ("timer-pill", pill(countdown(minutes: 25, after: 408))),
            ("timer-pill-paused", pill(countdown(minutes: 25, after: 408, paused: true))),
            ("timer-pill-hours", pill(countdown(minutes: 90, after: 1200))),
            ("timer-alert", alert(skipped: nil)),
            ("timer-alert-focus", alert(skipped: 0)),
            ("timer-alert-break", alert(skipped: 1)),
            ("timer-alert-long-break", alert(skipped: 7)),
        ]
    }
}

/// Reads nothing and keeps nothing. `Sendable` is safe, as it has no state.
nonisolated final class ForgetfulDefaults: UserDefaults, @unchecked Sendable {
    override func data(forKey defaultName: String) -> Data? { nil }
    override func set(_ value: Any?, forKey defaultName: String) {}
}
#endif
