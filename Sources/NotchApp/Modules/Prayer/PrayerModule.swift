import AppKit
import NotchCore
import Observation
import SwiftUI

/// Prayer times: the tab, the line under the clock, the pill and the alert. `NotchCore` decides
/// what there is to show and what to announce; this keeps it in step with the clock.
@Observable
final class PrayerModule: NotchModule {
    let id = ModuleID.prayer
    let tab: ModuleTab? = ModuleTab(symbol: "moon.stars", titleKey: "tab.title", table: "Prayer", tint: .green)

    /// Changed only by `refresh`, so that everything which reads them hears of it.
    private(set) var status: PrayerStatus
    /// The city `status` is for.
    private(set) var city: PrayerCity
    /// The Mac's clock reads differently from the city's.
    private(set) var isElsewhere = false
    private var isPillDue = false
    /// Goes up when the clock may have jumped, so that the countdowns on screen start again: a
    /// timeline keeps the dates it was given.
    private(set) var clockChanges = 0

    let player: PrayerPlayer
    @ObservationIgnored let context: ModuleContext
    /// False in snapshots: the views show the moment the clock gives and do not move.
    @ObservationIgnored let ticks: Bool
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private let macZone: () -> TimeZone
    @ObservationIgnored private var watch = PrayerWatch()
    @ObservationIgnored private var sound: PrayerSound
    @ObservationIgnored private let deadline = DeadlineTask()
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var isStarted = false
    /// Held for the last half hour before a prayer that will be announced.
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    init(
        context: ModuleContext, clock: @escaping () -> Date = { Date() },
        macZone: @escaping () -> TimeZone = { .autoupdatingCurrent },
        player: PrayerPlayer = PrayerPlayer(), ticks: Bool = true
    ) {
        self.context = context
        self.clock = clock
        self.macZone = macZone
        self.player = player
        self.ticks = ticks
        let settings = context.settings
        city = settings.prayerCity
        sound = settings.prayerSound
        status = PrayerStatus(calculator: Self.calculator(settings), city: settings.prayerCity, at: clock())
        refresh()
    }

    var now: Date { clock() }

    var homeNote: AnyView? {
        AnyView(PrayerNote(module: self))
    }

    /// The one way to stop a long file once its alert has gone and the tab is hidden.
    var menuItem: ModuleMenuItem? {
        guard player.isPlaying else { return nil }
        return ModuleMenuItem(title: text("menu.stopSound")) { [player] in player.stop() }
    }

    var pill: ModulePill? {
        guard isPillDue, let next = status.next else { return nil }
        return ModulePill(
            kind: .prayer, activatedAt: next.date,
            leading: AnyView(PrayerPillName(module: self, next: next)),
            trailing: AnyView(PrayerPillTime(module: self, next: next)))
    }

    func makeTabView() -> AnyView {
        AnyView(PrayerTabView(module: self))
    }

    func alertClicked(_ alert: NotchAlert) -> Bool {
        guard alert.kind == .prayerTime else { return false }
        player.stop()
        return true
    }

    func start() {
        isStarted = true
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification, mayJump: true)
        observe(NotificationCenter.default, .NSSystemClockDidChange, mayJump: true)
        observe(NotificationCenter.default, .NSSystemTimeZoneDidChange)
        observe(NotificationCenter.default, .NSCalendarDayChanged)
        let changes = Observations { [settings = context.settings] in
            (
                settings.prayerCity, settings.prayerMethod, settings.asrRule, settings.prayerPill,
                settings.prayerSound, settings.isOn(.prayerTime)
            )
        }
        observers.append(Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                refresh()
            }
        })
        refresh()
    }

    func stop() {
        isStarted = false
        deadline.cancel()
        observers.forEach { $0.cancel() }
        observers = []
        player.stop()
        holdActivity(false)
    }

    /// Announces what has come due, brings what is shown up to date and waits for the next change.
    func refresh() {
        let now = clock()
        let settings = context.settings
        let calculator = Self.calculator(settings)
        // Before `city` changes: a prayer that was due under the old choice is in the old city's time.
        if let moment = watch.due(calculator, at: now) { announce(moment) }

        let next = PrayerStatus(calculator: calculator, city: settings.prayerCity, at: now)
        if city != settings.prayerCity { city = settings.prayerCity }
        if status != next { status = next }
        let left = next.next.map { PrayerCountdown.secondsLeft(until: $0.date, from: now) }
        let pillDue = left.map(settings.prayerPill.shows) ?? false
        if isPillDue != pillDue { isPillDue = pillDue }
        let elsewhere = city.keepsAnotherTime(than: macZone(), at: now)
        if isElsewhere != elsewhere { isElsewhere = elsewhere }

        let isOn = settings.isOn(.prayerTime)
        if !isOn || sound != settings.prayerSound { player.stop() }
        sound = settings.prayerSound

        guard isStarted else { return }
        holdActivity(isOn && left.map { $0 <= 1800 } == true)
        // Also when nothing changed: a wake-up that came early must be repeated.
        deadline.schedule(next.nextChange) { [weak self] in self?.refresh() }
    }

    private static func calculator(_ settings: AppSettings) -> PrayerCalculator {
        PrayerCalculator(city: settings.prayerCity, method: settings.prayerMethod, asr: settings.asrRule)
    }

    private func announce(_ moment: PrayerMoment) {
        guard context.settings.isOn(.prayerTime) else { return }
        context.postAlert(NotchAlert(
            kind: .prayerTime, symbol: "moon.stars", message: text("alert.message", name(moment.prayer)),
            trailing: time(moment.date), tint: .neutral,
            // The prayer's own time, so that the queue drops it once it is ten minutes old.
            createdAt: moment.date, tab: .prayer, handlesClick: true))
        player.play(context.settings.prayerSound)
        sound = context.settings.prayerSound
    }

    /// Keeps the wake-up on time in an app that is never active.
    private func holdActivity(_ hold: Bool) {
        if hold, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "A prayer is near")
        } else if !hold, let held = activity {
            ProcessInfo.processInfo.endActivity(held)
            activity = nil
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, mayJump: Bool = false) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let self else { return }
                if mayJump { clockChanges += 1 }
                refresh()
            }
        })
    }
}
