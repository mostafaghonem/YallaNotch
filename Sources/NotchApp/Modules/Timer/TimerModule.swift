import AppKit
import NotchCore
import Observation
import SwiftUI

@Observable
final class TimerModule: NotchModule {
    let id = ModuleID.timer
    let tab: ModuleTab? = ModuleTab(symbol: "timer", titleKey: "tab.title", table: "Timer", tint: .orange)
    private(set) var engine: TimerEngine

    @ObservationIgnored let context: ModuleContext
    @ObservationIgnored private let store: TimerStore
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private let playSound: () -> Void
    /// False in snapshots: the views show the moment the clock gives and do not move.
    @ObservationIgnored let ticks: Bool
    @ObservationIgnored private let deadline = DeadlineTask()
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var isStarted = false
    /// Held while a timer runs. One at most.
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    init(
        context: ModuleContext, defaults: UserDefaults = .standard,
        clock: @escaping () -> Date = { Date() },
        playSound: @escaping () -> Void = { Chimes.timerFinished() },
        ticks: Bool = true
    ) {
        self.context = context
        self.clock = clock
        self.playSound = playSound
        self.ticks = ticks
        store = TimerStore(defaults: defaults)
        engine = store.restore(now: clock())
    }

    var now: Date { clock() }

    var homeCard: AnyView? {
        engine.status == .idle ? nil : AnyView(TimerHomeCard(module: self))
    }

    var pill: ModulePill? {
        guard let startedAt = engine.startedAt else { return nil }
        return ModulePill(
            kind: .timer, activatedAt: startedAt,
            leading: AnyView(TimerPillSymbol(module: self)), trailing: AnyView(TimerPillTime(module: self)))
    }

    func makeTabView() -> AnyView {
        AnyView(TimerTabView(module: self))
    }

    /// Completion has its own wake-up and depends on no view.
    func start() {
        isStarted = true
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)
        observe(NotificationCenter.default, .NSSystemClockDidChange)
        finishIfDue()
    }

    func stop() {
        isStarted = false
        holdActivity(false)
        deadline.cancel()
        observers.forEach { $0.cancel() }
        observers = []
    }

    func startMCPFocus(minutes: Int) throws -> Date {
        var result: Result<Date, Error> = .failure(MCPFailure.timerBusy)
        perform { engine, now in
            result = Result { try engine.startMCPFocus(minutes: minutes, now: now) }
        }
        return try result.get()
    }

    func stopMCPFocus() -> Bool {
        var stopped = false
        perform { engine, _ in
            stopped = engine.stopMCPFocus()
        }
        return stopped
    }

    /// Does what the user asked, after anything that is already due.
    func perform(_ action: (inout TimerEngine, Date) -> Void) {
        finishIfDue()
        var next = engine
        action(&next, clock())
        commit(next)
    }

    /// Alerts for a finish whose time has come, and waits for the next one.
    func finishIfDue() {
        var next = engine
        let events = next.tick(now: clock())
        commit(next)
        events.forEach(announce)
    }

    /// Saves changes only, and keeps the wake-up in step with the end date.
    private func commit(_ next: TimerEngine) {
        if next != engine {
            engine = next
            store.save(next)
        }
        guard isStarted else { return }
        holdActivity(engine.holdsOffAppNap)
        // Also when nothing changed: a wake-up that came early must be repeated.
        if case .running(let end) = engine.status {
            deadline.schedule(end) { [weak self] in self?.finishIfDue() }
        } else {
            deadline.cancel()
        }
    }

    /// Keeps the wake-up on time in an app that is never active. The Mac and its display may
    /// still sleep when idle.
    private func holdActivity(_ hold: Bool) {
        if hold, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "A timer is running")
        } else if !hold, let held = activity {
            ProcessInfo.processInfo.endActivity(held)
            activity = nil
        }
    }

    private func announce(_ event: TimerEvent) {
        switch event {
        case .finished(let session, let seconds):
            let l10n = context.l10n
            context.postAlert(NotchAlert(
                kind: .timerFinished, symbol: "timer",
                message: l10n("alert.\(session.rawValue)", table: "Timer"),
                trailing: TimerText.clock(seconds, of: seconds, locale: l10n.locale), tint: .warning,
                // When it was noticed: an alert dated to the end would be stale after sleep.
                createdAt: clock()))
            // The alert checks this itself; the sound goes with it.
            if !context.settings.disabledAlerts.contains(.timerFinished) { playSound() }
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let self else { return }
                finishIfDue()
            }
        })
    }
}
