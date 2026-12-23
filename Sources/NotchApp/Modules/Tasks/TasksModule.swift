import AppKit
import NotchCore
import Observation
import SwiftUI

@Observable
final class TasksModule: NotchModule {
    let id = ModuleID.tasks
    let tab: ModuleTab? = ModuleTab(symbol: "checklist", titleKey: "tab.title", table: "Tasks", tint: .pink)

    private(set) var store: TaskStore
    /// The moment the views answer for. It moves only when an answer of the plan can change.
    private(set) var moment: Date
    private(set) var draft: TaskDraft
    /// Grows each time a task is picked to be edited.
    private(set) var focusRequest = 0
    /// The task saved last, for the list to show.
    private(set) var lastSaved: UUID?
    private(set) var savedForTomorrow = false
    private(set) var hoveredTask: UUID?
    /// Tasks of earlier days ticked while the tab shows. They stay listed until it goes, so that a
    /// stray tick can be taken back.
    private var ticked: Set<UUID> = []

    @ObservationIgnored let context: ModuleContext
    @ObservationIgnored private let clock: () -> Date
    /// Asked for each time, as the time zone may change.
    @ObservationIgnored private let currentCalendar: () -> Calendar
    @ObservationIgnored private var announcer: TaskAnnouncer
    @ObservationIgnored private var day: TaskDay
    /// Starts noticed while the tab showed, with the date of their alert. Posted when it goes, so
    /// that one ticked meanwhile is not announced.
    @ObservationIgnored private var held: [(task: TaskItem, date: Date)] = []
    /// Alerts posted that may still be waiting or showing, so that they can be taken back.
    @ObservationIgnored private var posted: [(task: TaskItem, alert: NotchAlert.ID)] = []
    @ObservationIgnored private let deadline = DeadlineTask()
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var isTabVisible = false

    /// Nothing is read from disk until `start()`.
    init(
        context: ModuleContext, file: URL? = TasksModule.standardFile,
        clock: @escaping () -> Date = { Date() }, calendar: @escaping () -> Calendar = { .current }
    ) {
        self.context = context
        self.clock = clock
        currentCalendar = calendar
        store = TaskStore(file: file)
        let now = clock()
        moment = now
        draft = TaskDraft(now: now, calendar: calendar())
        announcer = TaskAnnouncer(after: now)
        day = TaskDay(now, calendar: calendar())
    }

    /// `Application Support/<bundle id>/tasks.json`.
    static var standardFile: URL? {
        guard let identifier = Bundle.main.bundleIdentifier,
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return support.appending(path: identifier).appending(path: "tasks.json")
    }

    // MARK: - What shows

    var calendar: Calendar { currentCalendar() }

    var today: [TaskItem] { store.plan.today(at: moment, calendar: calendar) }

    /// Only tomorrow for now; the later days are shown once the list groups them by day.
    var tomorrow: [TaskItem] {
        let next = TaskDay(moment, calendar: calendar).adding(days: 1)
        return store.plan.later(at: moment, calendar: calendar).first { $0.day == next }?.tasks ?? []
    }

    var earlier: [TaskItem] {
        var plan = store.plan
        for index in plan.items.indices where ticked.contains(plan.items[index].id) {
            plan.items[index].isDone = false
        }
        let shown = plan.earlier(at: moment, calendar: calendar).map(\.id)
        return shown.compactMap { id in store.plan.items.first { $0.id == id } }
    }

    func state(of task: TaskItem) -> TaskState {
        store.plan.state(of: task, at: moment, calendar: calendar)
    }

    var homeCard: AnyView? {
        store.plan.forHome(at: moment, calendar: calendar).map {
            AnyView(TaskHomeCard(module: self, task: $0))
        }
    }

    func makeTabView() -> AnyView {
        AnyView(TasksTabView(module: self))
    }

    func text(_ key: String) -> String {
        context.l10n(key, table: "Tasks")
    }

    /// In the way of the user's clock. The time is put on a fixed day in GMT and read back there.
    func timeText(_ time: ClockTime) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: context.l10n.locale)
        style.timeZone = .gmt
        return time.pickerDate.formatted(style)
    }

    // MARK: - Life

    func start() {
        isStarted = true
        let now = clock()
        store.load(now: now, calendar: calendar)
        // Nothing that started before now is announced.
        announcer = TaskAnnouncer(after: now)
        day = TaskDay(now, calendar: calendar)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            observe(NotificationCenter.default, name)
        }
        refresh()
    }

    func stop() {
        isStarted = false
        observers.forEach { $0.cancel() }
        observers = []
        deadline.cancel()
        holdActivity(false)
        // Nothing is left to show them.
        held = []
        leaveTab()
        posted = []
    }

    func tabVisibilityChanged(_ visible: Bool) {
        guard visible else {
            leaveTab()
            return
        }
        isTabVisible = true
        refresh()
        resetDraft()
    }

    /// Undo, what was typed and the ticks of earlier days last as long as the tab.
    private func leaveTab() {
        isTabVisible = false
        resetDraft()
        store.commitRemovals()
        store.forgetSetAside()
        ticked = []
        savedForTomorrow = false
        hoveredTask = nil
        postHeld()
    }

    // MARK: - The clock

    /// Brings the views, the announcements and the next wake-up up to the present.
    func refresh() {
        let now = clock()
        moment = now
        let today = TaskDay(now, calendar: calendar)
        if today != day {
            day = today
            store.dropOldDone(now: now, calendar: calendar)
        }
        announce(now)
        retractStale()
        schedule(now)
    }

    private func schedule(_ now: Date) {
        guard isStarted else { return }
        // Waking late by App Nap would announce late, so it is held off in the hour before a start.
        holdActivity(store.plan.items.contains { task in
            guard state(of: task) == .upcoming, let start = task.interval(in: calendar)?.start else { return false }
            return start.timeIntervalSince(now) <= 60 * 60
        })
        deadline.schedule(store.plan.nextChange(after: now, calendar: calendar)) { [weak self] in
            self?.refresh()
        }
    }

    private func holdActivity(_ hold: Bool) {
        if hold, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "A task starts soon")
        } else if !hold, let held = activity {
            ProcessInfo.processInfo.endActivity(held)
            activity = nil
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let self else { return }
                // The zone is cached, and this may be the news that it changed.
                NSTimeZone.resetSystemTimeZone()
                refresh()
            }
        })
    }

    // MARK: - Alerts

    private func announce(_ now: Date) {
        for task in announcer.due(store.plan, now: now, calendar: calendar) {
            guard let start = task.interval(in: calendar)?.start else { continue }
            held.append((task, TaskAnnouncer.alertDate(start: start, noticed: now)))
        }
        if !isTabVisible { postHeld() }
    }

    private func postHeld() {
        let waiting = held
        held = []
        for (noticed, date) in waiting {
            // As it is now: it may have been ticked, deleted or moved since.
            guard let task = store.plan.stillStarted(noticed, at: moment, calendar: calendar) else { continue }
            let alert = alert(for: task, date: date)
            posted.append((task, alert.id))
            context.postAlert(alert)
        }
    }

    /// An alert can wait behind the open panel, or for another one, and its task can change while it
    /// waits. Taken back whenever it no longer tells the truth. Called from refresh and after each change.
    private func retractStale() {
        let stale = posted.filter { !store.plan.stillAnnounces($0.task, at: moment, calendar: calendar) }
        guard !stale.isEmpty else { return }
        // Off the list first: taking an alert back can lead here again, by way of the tab on screen.
        posted.removeAll { entry in stale.contains { $0.alert == entry.alert } }
        stale.forEach { context.retractAlert($0.alert) }
    }

    func alert(for task: TaskItem, date: Date) -> NotchAlert {
        let l10n = context.l10n
        // Isolated, so that the title keeps its own direction inside the sentence.
        let title = "\u{2068}\(task.title)\u{2069}"
        return NotchAlert(
            kind: .taskStarted, symbol: "checklist", message: l10n("alert.message", table: "Tasks", title),
            trailing: l10n("alert.until", table: "Tasks", timeText(task.to)), tint: .positive,
            createdAt: date, tab: .tasks)
    }

    // MARK: - What the user does

    var title: String {
        get { draft.title }
        set {
            draft.title = newValue
            savedForTomorrow = false
        }
    }

    var from: ClockTime {
        get { draft.from }
        set { draft.setFrom(newValue) }
    }

    var to: ClockTime {
        get { draft.to }
        set { draft.setTo(newValue) }
    }

    var canSave: Bool { TaskDraft.cleaned(draft.title) != nil }

    /// Saves the row and leaves it ready for the next task.
    func save() {
        // First, so that what is due is judged by the list as it was.
        refresh()
        let isEarlier = draft.editing.map { id in earlier.contains { $0.id == id } } ?? false
        guard let saving = draft.saving(now: moment, calendar: calendar, isEarlier: isEarlier) else { return }
        let task = saving.task
        store.put(task)
        lastSaved = task.id
        savedForTomorrow = saving.isMovedToTomorrow
        resetDraft()
        retractStale()
        schedule(moment)
    }

    /// Return in a time field saves too, and the row is then ready for the next title.
    func saveFromTimeField() {
        save()
        focusRequest += 1
    }

    /// The cancel button: gives up the edit, and the keyboard with it.
    func cancelEditing() {
        resetDraft()
        for case let panel as NotchPanel in NSApp.windows {
            panel.releaseKeyboard()
        }
    }

    /// Gives up what is in the row.
    func resetDraft() {
        draft = TaskDraft(now: clock(), calendar: calendar)
    }

    func edit(_ task: TaskItem) {
        draft = TaskDraft(editing: task)
        savedForTomorrow = false
        focusRequest += 1
    }

    func toggleDone(_ task: TaskItem) {
        let wasEarlier = earlier.contains { $0.id == task.id }
        change { store in store.setDone(task.id, !task.isDone) }
        if draft.editing == task.id { draft.noteDone(!task.isDone) }
        if wasEarlier { ticked.insert(task.id) }
    }

    func delete(_ task: TaskItem) {
        if draft.editing == task.id { resetDraft() }
        hoveredTask = nil
        change { $0.remove(task.id) }
    }

    func undo() {
        change { $0.undo() }
    }

    func hover(_ id: UUID, _ isOver: Bool) {
        if isOver {
            hoveredTask = id
        } else if hoveredTask == id {
            hoveredTask = nil
        }
    }

    private func change(_ apply: (inout TaskStore) -> Void) {
        refresh()
        apply(&store)
        retractStale()
        schedule(moment)
    }

    #if DEBUG
    /// The row a snapshot's list is scrolled to.
    @ObservationIgnored var previewTop: UUID?

    /// Reads the file as a launch does, for snapshots of what can go wrong with it.
    func previewLoad() {
        store.load(now: moment, calendar: calendar)
    }

    /// Puts a fixed state on the module, for snapshots.
    func preview(
        _ items: [TaskItem], title: String = "", editing: UUID? = nil, deleted: UUID? = nil, hovered: UUID? = nil
    ) {
        items.forEach { store.put($0) }
        if let deleted { store.remove(deleted) }
        if let editing, let task = store.plan.items.first(where: { $0.id == editing }) {
            draft = TaskDraft(editing: task)
        } else {
            draft.title = title
        }
        hoveredTask = hovered
    }
    #endif
}
