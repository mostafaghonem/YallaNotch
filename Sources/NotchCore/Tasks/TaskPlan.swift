import Foundation

/// Where a task stands at a moment. Done wins over everything; a start belongs to `now`, an end does not.
public enum TaskState: Equatable, Sendable {
    case done, now, upcoming, over
}

/// The rules of a list of tasks. Pure: the moment and the calendar are always passed in, never read.
public struct TaskPlan: Equatable, Sendable {
    public var items: [TaskItem]

    public init(items: [TaskItem]) {
        self.items = items
    }

    public func state(of task: TaskItem, at moment: Date, calendar: Calendar) -> TaskState {
        if task.isDone { return .done }
        guard let interval = task.interval(in: calendar) else { return .over }
        if moment < interval.start { return .upcoming }
        return moment < interval.end ? .now : .over
    }

    /// Every task of today, done or not, over or not, plus an earlier day's task that is running now.
    public func today(at moment: Date, calendar: Calendar) -> [TaskItem] {
        let today = TaskDay(moment, calendar: calendar)
        let found = placed(calendar).filter {
            $0.item.day == today || ($0.item.day < today && isRunning($0, at: moment))
        }
        return ordered(found).map(\.item)
    }

    /// The tasks of one later day, done or not. Nearest day first; a day without tasks is not there.
    public struct DayGroup: Equatable, Sendable, Identifiable {
        public let day: TaskDay
        public let tasks: [TaskItem]

        public var id: TaskDay { day }
    }

    /// Every task of a day after today, grouped by day. All later days, so that a change of zone or
    /// clock hides nothing.
    public func later(at moment: Date, calendar: Calendar) -> [DayGroup] {
        let today = TaskDay(moment, calendar: calendar)
        let future = ordered(placed(calendar).filter { $0.item.day > today })
        let days = Set(future.map(\.item.day)).sorted()
        return days.map { day in
            DayGroup(day: day, tasks: future.filter { $0.item.day == day }.map(\.item))
        }
    }

    /// What the card on Home shows of today: a window of `limit` tasks, and the counts over all of today.
    public struct HomeList: Equatable, Sendable {
        /// At most `limit`, in the order of today's list.
        public let tasks: [TaskItem]
        /// Today's tasks that are not in `tasks`.
        public let hidden: Int
        public let done: Int
        public let total: Int
    }

    /// When all fit, all are shown. Otherwise the window starts at the running task, else the next one,
    /// else it is the last ones, and it is always full, so a window at the end moves back.
    ///
    /// `keeping` names the tasks that were shown before one of them was ticked: they stay, so that the
    /// tick can be taken back. When none of them is left in today's list, the window is chosen afresh.
    public func homeList(at moment: Date, calendar: Calendar, limit: Int, keeping: [UUID] = []) -> HomeList {
        let all = today(at: moment, calendar: calendar)
        let total = all.count
        let done = all.filter(\.isDone).count
        guard limit >= 1 else {
            return HomeList(tasks: [], hidden: total, done: done, total: total)
        }
        let kept = Array(all.filter { keeping.contains($0.id) }.prefix(limit))
        if !kept.isEmpty {
            return HomeList(tasks: kept, hidden: total - kept.count, done: done, total: total)
        }
        guard total > limit else {
            return HomeList(tasks: all, hidden: 0, done: done, total: total)
        }
        let first = all.firstIndex { state(of: $0, at: moment, calendar: calendar) == .now }
            ?? all.firstIndex { state(of: $0, at: moment, calendar: calendar) == .upcoming }
            ?? total
        let start = min(first, total - limit)
        return HomeList(
            tasks: Array(all[start..<start + limit]), hidden: total - limit, done: done, total: total)
    }

    /// Undone tasks of an earlier day that are not running now. Newest day first, then by start.
    public func earlier(at moment: Date, calendar: Calendar) -> [TaskItem] {
        let today = TaskDay(moment, calendar: calendar)
        let found = placed(calendar).filter {
            !$0.item.isDone && $0.item.day < today && !isRunning($0, at: moment)
        }
        let newestFirst = found.sorted { a, b in
            a.item.day == b.item.day ? precedes(a, b) : b.item.day < a.item.day
        }
        return newestFirst.map(\.item)
    }

    /// The task to show at home: a running one (the latest started), else the one that starts soonest
    /// within the next 60 minutes. Looks at all items, so a task of tomorrow counts before midnight.
    public func forHome(at moment: Date, calendar: Calendar) -> TaskItem? {
        let undone = placed(calendar).filter { !$0.item.isDone }
        let running = undone.filter { isRunning($0, at: moment) }
        let latestStarted = running.sorted { a, b in
            a.start == b.start ? precedes(a, b) : a.start > b.start
        }
        if let current = latestStarted.first { return current.item }
        let limit = moment.addingTimeInterval(60 * 60)
        let soon = undone.filter { $0.start > moment && $0.start <= limit }
        return ordered(soon).first?.item
    }

    /// Undone tasks that started after `after`, up to and including `upTo`, and still run at `upTo`.
    /// This is what is announced after a sleep: a task that is over is not.
    public func started(after: Date, upTo: Date, calendar: Calendar) -> [TaskItem] {
        guard after < upTo else { return [] }
        let found = placed(calendar).filter {
            !$0.item.isDone && $0.start > after && $0.start <= upTo && isRunning($0, at: upTo)
        }
        return ordered(found).map(\.item)
    }

    /// `noticed` as it is now, if the news that it started is still true: it has not been ticked,
    /// deleted or moved since, and still runs.
    public func stillStarted(_ noticed: TaskItem, at moment: Date, calendar: Calendar) -> TaskItem? {
        items.first { task in
            task.id == noticed.id && task.day == noticed.day && task.from == noticed.from
                && state(of: task, at: moment, calendar: calendar) == .now
        }
    }

    /// Whether an alert made for `announced` still tells the truth: the task still runs, under the
    /// same title and until the same time.
    public func stillAnnounces(_ announced: TaskItem, at moment: Date, calendar: Calendar) -> Bool {
        guard let task = stillStarted(announced, at: moment, calendar: calendar) else { return false }
        return task.title == announced.title && task.to == announced.to
    }

    /// The first moment after `moment` at which an answer above can change: a start, an end, an hour before
    /// a start of an undone task, or midnight. Of the done ones only the end of a task that ran past
    /// midnight counts, because it is in today's list until then.
    public func nextChange(after moment: Date, calendar: Calendar) -> Date? {
        var changes: [Date] = []
        if let midnight = gregorian(in: calendar).dateInterval(of: .day, for: moment)?.end {
            changes.append(midnight)
        }
        let today = TaskDay(moment, calendar: calendar)
        for task in placed(calendar) {
            guard let interval = task.interval else { continue }
            if task.item.isDone {
                if task.item.day < today { changes.append(interval.end) }
                continue
            }
            changes += [interval.start, interval.end, interval.start.addingTimeInterval(-60 * 60)]
        }
        return changes.filter { $0 > moment }.min()
    }

    /// The plan without the done tasks of earlier days that are not running now. Keeps the order of the rest.
    public func withoutOldDone(at moment: Date, calendar: Calendar) -> TaskPlan {
        let today = TaskDay(moment, calendar: calendar)
        let kept = placed(calendar).filter {
            !($0.item.isDone && $0.item.day < today && !isRunning($0, at: moment))
        }
        return TaskPlan(items: kept.map(\.item))
    }

    // MARK: - Helpers

    /// An item with its place in `items` and its interval, computed once per call.
    private struct Placed {
        let index: Int
        let item: TaskItem
        let interval: DateInterval?

        /// A task whose day does not exist sorts first and is never running; the calendar cannot place it.
        var start: Date { interval?.start ?? .distantPast }
        var end: Date { interval?.end ?? .distantPast }
    }

    private func placed(_ calendar: Calendar) -> [Placed] {
        items.enumerated().map { offset, item in
            Placed(index: offset, item: item, interval: item.interval(in: calendar))
        }
    }

    /// Running means `start <= moment < end`, whether or not the task is done.
    private func isRunning(_ task: Placed, at moment: Date) -> Bool {
        guard let interval = task.interval else { return false }
        return interval.start <= moment && moment < interval.end
    }

    /// The order of the rules: by start, then end, then the place in `items`. Never relies on a stable sort.
    private func precedes(_ a: Placed, _ b: Placed) -> Bool {
        if a.start != b.start { return a.start < b.start }
        if a.end != b.end { return a.end < b.end }
        return a.index < b.index
    }

    private func ordered(_ tasks: [Placed]) -> [Placed] {
        tasks.sorted { precedes($0, $1) }
    }
}
