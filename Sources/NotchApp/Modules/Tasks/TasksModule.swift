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
    /// The task saved last, for the list to show, and a count that also tells of saving it again.
    private(set) var lastSaved: UUID?
    private(set) var saveCount = 0
    /// Saved for another day: its row stands out for a moment.
    private(set) var flashed: UUID?
    /// The month shown while a day is being picked. Nil while the list shows.
    private(set) var pickerMonth: TaskMonth?
    /// What the card on Home showed before a tick there, so that the ticked task keeps its place.
    private var homeKept: [UUID] = []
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
    /// Alerts posted that may still be waiting or showing, so that they can be taken back.
    @ObservationIgnored private var posted: [(task: TaskItem, alert: NotchAlert.ID)] = []
    @ObservationIgnored private let deadline = DeadlineTask()
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var flash: Task<Void, Never>?
    /// Home asked for a new task: the tab takes the keyboard once it is there.
    @ObservationIgnored private var wantsKeyboard = false
    @ObservationIgnored private var homeCards = 0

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

    var later: [TaskPlan.DayGroup] { store.plan.later(at: moment, calendar: calendar) }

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

    var homeCard: AnyView? { AnyView(TaskHomeCard(module: self)) }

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

    // MARK: - Days

    var todayDay: TaskDay { TaskDay(moment, calendar: calendar) }

    /// The day the row will save for. A task left from earlier that is given new times moves, so
    /// what it will be saved as is asked rather than the day it has.
    var shownDay: TaskDay {
        if draft.pickedDay == nil, let id = draft.editing, earlier.contains(where: { $0.id == id }),
            let saving = draft.saving(now: moment, calendar: calendar, isEarlier: true) {
            return saving.task.day
        }
        return draft.shownDay(now: moment, calendar: calendar)
    }

    /// The day the task being edited already has, which may be picked again although it has passed.
    var ownDay: TaskDay? {
        draft.editing.flatMap { id in store.plan.items.first { $0.id == id }?.day }
    }

    /// The days that have tasks.
    var busyDays: Set<TaskDay> { Set(store.plan.items.map(\.day)) }

    /// Days are read and written on a Gregorian calendar at a fixed zone, as they are stored.
    private func format(_ day: TaskDay, _ style: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)
        guard let date = calendar.date(from: parts) else { return "" }
        return date.formatted(style(Date.FormatStyle(locale: context.l10n.locale, calendar: calendar, timeZone: .gmt)))
    }

    /// Today, Tomorrow, or the date with its weekday.
    func dayName(_ day: TaskDay, wide: Bool = false) -> String {
        if day == todayDay { return text("day.today") }
        if day == todayDay.adding(days: 1) { return text("day.tomorrow") }
        return format(day) { style in
            let dated = style.weekday(wide ? .wide : .abbreviated).day().month(.abbreviated)
            return day.year == todayDay.year ? dated : dated.year()
        }
    }

    func shortDate(_ day: TaskDay) -> String {
        format(day) { $0.day().month(.abbreviated) }
    }

    func fullDate(_ day: TaskDay) -> String {
        format(day) { $0.weekday(.wide).day().month(.wide).year() }
    }

    func monthName(_ month: TaskMonth) -> String {
        format(month.first) { $0.month(.wide).year() }
    }

    func dayNumber(_ day: TaskDay) -> String {
        day.day.formatted(.number.locale(context.l10n.locale))
    }

    var isPickingDay: Bool { pickerMonth != nil }

    func toggleDayPicker() {
        pickerMonth = isPickingDay ? nil : TaskMonth(containing: shownDay)
    }

    func closeDayPicker() {
        pickerMonth = nil
    }

    /// The first month with a day that can be chosen.
    var firstMonth: TaskMonth {
        TaskMonth(containing: min(todayDay, ownDay ?? todayDay))
    }

    func showMonth(_ offset: Int) {
        guard let month = pickerMonth?.adding(months: offset), month >= firstMonth else { return }
        pickerMonth = month
    }

    func pick(_ day: TaskDay) {
        draft.pick(day)
        savedForTomorrow = false
        closeDayPicker()
    }

    /// Escape in a field: it closes the month first, and the field is left as it was.
    func escapeFromField() -> Bool {
        guard !isPickingDay else {
            closeDayPicker()
            return false
        }
        resetDraft()
        return true
    }

    /// With no field being typed into, Escape closes the month before the panel.
    var escapeAction: (() -> Void)? {
        isPickingDay ? { [weak self] in self?.closeDayPicker() } : nil
    }

    // MARK: - Home

    static let homeRows = 4

    var homeList: TaskPlan.HomeList {
        store.plan.homeList(at: moment, calendar: calendar, limit: Self.homeRows, keeping: homeKept)
    }

    func tickFromHome(_ task: TaskItem) {
        if homeKept.isEmpty { homeKept = homeList.tasks.map(\.id) }
        toggleDone(task)
    }

    func homeCardAppeared() {
        homeCards += 1
    }

    /// The card is gone with the panel, or another tab: what was kept in place can move on. Later,
    /// as one copy of the card can go while another comes.
    func homeCardDisappeared() {
        homeCards -= 1
        Task {
            if homeCards <= 0 { homeKept = [] }
        }
    }

    func openFromHome() {
        context.openTab(.tasks)
    }

    func addFromHome() {
        wantsKeyboard = true
        context.openTab(.tasks)
    }

    /// Called once the tab is on screen: a field made after the request would not see it.
    func takeKeyboardRequest() {
        guard wantsKeyboard else { return }
        wantsKeyboard = false
        focusRequest += 1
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
        leaveTab()
        posted = []
    }

    func tabVisibilityChanged(_ visible: Bool) {
        guard visible else {
            leaveTab()
            return
        }
        refresh()
        resetDraft()
    }

    /// Undo, what was typed and the ticks of earlier days last as long as the tab.
    private func leaveTab() {
        resetDraft()
        store.commitRemovals()
        store.retrySave()
        store.forgetSetAside()
        ticked = []
        savedForTomorrow = false
        hoveredTask = nil
        wantsKeyboard = false
        standOut(nil)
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
        announce(now, from: store.plan)
        retractStale()
        schedule(now)
    }

    private func schedule(_ now: Date) {
        guard isStarted else { return }
        // Waking late by App Nap would announce late, so it is held off in the hour before a start.
        holdActivity(store.plan.items.contains { task in
            guard !task.isDone, let start = task.interval(in: calendar)?.start, start > now else { return false }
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

    /// Also while the tab shows: the alert stands in the panel's top row.
    private func announce(_ now: Date, from plan: TaskPlan) {
        for noticed in announcer.due(plan, now: now, calendar: calendar) {
            guard let start = noticed.interval(in: calendar)?.start,
                // As it is now: it may have been ticked, deleted or moved since.
                let task = store.plan.stillStarted(noticed, at: moment, calendar: calendar)
            else { continue }
            let alert = alert(for: task, date: TaskAnnouncer.alertDate(start: start, noticed: now))
            // On the list first: posting can lead back here, by way of the tab on screen.
            posted.append((task, alert.id))
            context.postAlert(alert)
        }
    }

    /// An alert can wait for another one, and its task can change while it waits or shows. It is
    /// taken back whenever it no longer tells the truth. Called from refresh and after each change.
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
            trailing: l10n("alert.until", table: "Tasks", timeText(task.to)), tint: .pink,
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
        saveCount += 1
        standOut(task.day == todayDay ? nil : task.id)
        savedForTomorrow = saving.isMovedToTomorrow
        resetDraft()
        retractStale()
        schedule(moment)
    }

    private func standOut(_ id: UUID?) {
        flash?.cancel()
        flashed = id
        guard id != nil else { return }
        flash = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.flashed = nil
        }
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
        closeDayPicker()
    }

    func edit(_ task: TaskItem) {
        draft = TaskDraft(editing: task)
        closeDayPicker()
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

    func addFromMCP(_ rows: [MCPNewTask]) throws -> [UUID] {
        let now = clock(), before = store.plan
        let ids = try store.addFromMCP(rows, now: now, calendar: calendar)
        finishMCPChange(at: now, from: before)
        return ids
    }

    func completeFromMCP(id: UUID, done: Bool) throws {
        guard draft.editing != id else { throw MCPFailure.editing }
        let now = clock(), before = store.plan
        try store.completeFromMCP(id: id, done: done)
        finishMCPChange(at: now, from: before)
    }

    private func finishMCPChange(at now: Date, from before: TaskPlan) {
        // Only previously open tasks can have started since the last wake.
        // Leave rollover and its separate cleanup save to the normal refresh.
        moment = now
        announce(now, from: before)
        retractStale()
        schedule(now)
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
        _ items: [TaskItem], title: String = "", editing: UUID? = nil, deleted: UUID? = nil, hovered: UUID? = nil,
        picked: TaskDay? = nil, month: TaskMonth? = nil, isPicking: Bool = false, flashed: UUID? = nil
    ) {
        items.forEach { store.put($0) }
        if let deleted { store.remove(deleted) }
        if let editing, let task = store.plan.items.first(where: { $0.id == editing }) {
            draft = TaskDraft(editing: task)
        } else {
            draft.title = title
        }
        hoveredTask = hovered
        if let picked { draft.pick(picked) }
        if isPicking { toggleDayPicker() }
        if let month { pickerMonth = month }
        self.flashed = flashed
    }
    #endif
}
