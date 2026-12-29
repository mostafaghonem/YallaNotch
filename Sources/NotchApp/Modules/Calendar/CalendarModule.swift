import AppKit
import NotchCore
import Observation
import SwiftUI

@Observable
final class CalendarModule: NotchModule {
    let id = ModuleID.calendar
    let tab: ModuleTab? = ModuleTab(symbol: "calendar", titleKey: "tab.title", table: "Calendar", tint: .purple)

    /// Read when the app starts and whenever the tab is shown.
    private(set) var access = CalendarAccess.notAsked
    private(set) var isRequesting = false
    /// Nil until the events have arrived, and without access.
    private(set) var agenda: Agenda?
    /// The moment the agenda was built for.
    private(set) var builtAt: Date
    /// The day chosen in the strip. Nil is today.
    var selection: DateComponents?

    @ObservationIgnored let context: ModuleContext
    @ObservationIgnored private let store: any CalendarStore
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private let currentCalendar: () -> Calendar
    @ObservationIgnored let openCalendar: () -> Void
    @ObservationIgnored let openPrivacySettings: () -> Void
    /// False in snapshots: the views show the moment the clock gives and do not move.
    @ObservationIgnored let ticks: Bool
    /// What the store last gave. Nil before the first fetch.
    @ObservationIgnored private var events: [CalendarEvent]?
    @ObservationIgnored private var fetchedWindow: DateInterval?
    @ObservationIgnored private let deadline = DeadlineTask()
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var fetch: Task<Void, Never>?
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var allowPin = AllowPin()
    @ObservationIgnored private let pinDeadline = DeadlineTask()

    init(
        context: ModuleContext, store: any CalendarStore = EventKitStore(),
        clock: @escaping () -> Date = { Date() },
        calendar: @escaping () -> Calendar = { .autoupdatingCurrent },
        openCalendar: @escaping () -> Void = { CalendarModule.openCalendarApp() },
        openPrivacySettings: @escaping () -> Void = { CalendarModule.openPrivacyPane() },
        ticks: Bool = true
    ) {
        self.context = context
        self.store = store
        self.clock = clock
        currentCalendar = calendar
        self.openCalendar = openCalendar
        self.openPrivacySettings = openPrivacySettings
        self.ticks = ticks
        builtAt = clock()
    }

    var now: Date { clock() }

    var calendar: Calendar { currentCalendar() }

    /// The clock too, for a wake-up that comes late. `builtAt` is what redraws Home when an event
    /// comes within reach and nothing else about the agenda changes.
    var homeEvent: CalendarEvent? {
        agenda?.homeEvent(at: max(builtAt, clock()))
    }

    var homeCard: AnyView? {
        homeEvent.map { AnyView(CalendarHomeCard(module: self, event: $0)) }
    }

    func makeTabView() -> AnyView {
        AnyView(CalendarTabView(module: self))
    }

    func start() {
        isStarted = true
        refresh()
    }

    func stop() {
        isStarted = false
        updatePin { $0.hidden() }
        deactivate()
    }

    func tabVisibilityChanged(_ visible: Bool) {
        guard visible else {
            updatePin { $0.hidden() }
            return
        }
        selection = nil
        refresh()
    }

    /// The Allow button. `AllowPin` says how long the surface is held open around the question.
    func requestAccess() {
        guard !isRequesting else { return }
        isRequesting = true
        updatePin { $0.asked() }
        Task {
            await store.requestAccess()
            isRequesting = false
            updatePin { $0.answered(granted: store.access == .granted, now: clock()) }
            refresh()
        }
    }

    /// Passes the change on to the surface, and keeps the wake-up in step with it.
    private func updatePin(_ change: (inout AllowPin) -> Void) {
        change(&allowPin)
        context.setPinned(allowPin.isHeld)
        // Also when nothing changed: a wake-up that came early must be repeated.
        pinDeadline.schedule(allowPin.deadline) { [weak self] in
            self?.updatePin { $0.deadlineReached(now: Date()) }
        }
    }

    /// Reads the access anew. With it, watches for changes and fetches again; without it, does
    /// nothing and forgets what it had.
    func refresh() {
        fetchedWindow = nil
        access = store.access
        guard access == .granted else {
            deactivate()
            return
        }
        guard isStarted else { return }
        watch()
        // What is already here, at once: the day or the zone may have changed.
        rebuild()
        fetch?.cancel()
        let window = AgendaBuilder.window(now: clock(), calendar: calendar)
        fetch = Task { [weak self, store] in
            let events = await store.events(in: window)
            guard !Task.isCancelled, store.access == .granted else { return }
            self?.show(events, fetchedIn: window)
        }
    }

    /// Takes these events as the calendar's. The store's answers arrive here, and fixtures.
    func show(_ events: [CalendarEvent], fetchedIn window: DateInterval? = nil) {
        fetchedWindow = window
        access = .granted
        self.events = events
        rebuild()
    }

    func mcpBusy(in window: DateInterval) -> [DateInterval]? {
        guard let events, let fetchedWindow,
              fetchedWindow.start <= window.start, window.end <= fetchedWindow.end
        else { return nil }
        return MCPDay.busy(events, permitted: store.access == .granted, window: window)
    }

    private func rebuild() {
        guard let events else { return }
        let now = clock()
        let next = AgendaBuilder.build(events: events, now: now, calendar: calendar)
        builtAt = now
        agenda = next
        guard isStarted else { return }
        deadline.schedule(next.nextChange(after: now)) { [weak self] in self?.refresh() }
    }

    private func deactivate() {
        fetch?.cancel()
        fetch = nil
        deadline.cancel()
        observers.forEach { $0.cancel() }
        observers = []
        fetchedWindow = nil
        events = nil
        agenda = nil
    }

    /// Midnight has the deadline. These are what can move it, or change the events.
    private func watch() {
        guard observers.isEmpty else { return }
        observe(store.changes())
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)
        observe(NotificationCenter.default, .NSSystemClockDidChange)
        observe(NotificationCenter.default, .NSSystemTimeZoneDidChange)
        // The first day of the week and the kind of calendar.
        observe(NotificationCenter.default, NSLocale.currentLocaleDidChangeNotification)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        observe(center.notifications(named: name).map { _ in () })
    }

    private func observe<Changes: AsyncSequence>(_ changes: Changes)
    where Changes.Element == Void, Changes.Failure == Never {
        observers.append(Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                refresh()
            }
        })
    }

    /// EventKit documents no way to show a given event or day in Calendar, so this opens the app.
    static func openCalendarApp() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    static func openPrivacyPane() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
        guard let url = URL(string: pane) else { return }
        NSWorkspace.shared.open(url)
    }
}
