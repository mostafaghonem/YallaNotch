import Foundation

/// The tasks, saved to one file after every change. Without a file they are kept in memory only.
public struct TaskStore: Sendable {
    public enum Trouble: Equatable, Sendable {
        /// The file was damaged. It was kept beside the new one.
        case setAside
        /// The file is there and cannot be read, or set aside, so it is left alone and nothing is saved.
        case unreadable
        /// The last change could not be written.
        case notSaved
    }

    private struct Saved: Codable, Sendable {
        var items: [TaskItem]
    }

    public private(set) var plan = TaskPlan(items: [])
    /// Deleted, and where each was, while that can still be undone. Latest last.
    private var removed: [(item: TaskItem, index: Int)] = []
    private var storage: SavedFile<Saved>

    public init(file: URL?) {
        storage = SavedFile(url: file)
    }

    public var trouble: Trouble? {
        switch storage.trouble {
        case .setAside?: .setAside
        case .unreadable?: .unreadable
        case .notSaved?: .notSaved
        case nil: nil
        }
    }

    public var canUndo: Bool { !removed.isEmpty }

    public mutating func load(now: Date, calendar: Calendar) {
        guard let saved = storage.load() else { return }
        plan = TaskPlan(items: saved.items)
        dropOldDone(now: now, calendar: calendar)
    }

    /// Adds a task, or replaces the one with its id.
    public mutating func put(_ task: TaskItem) {
        if let index = plan.items.firstIndex(where: { $0.id == task.id }) {
            guard plan.items[index] != task else { return }
            plan.items[index] = task
        } else {
            plan.items.append(task)
        }
        save()
    }

    public mutating func setDone(_ id: UUID, _ isDone: Bool) {
        guard var task = plan.items.first(where: { $0.id == id }) else { return }
        task.isDone = isDone
        put(task)
    }

    public mutating func remove(_ id: UUID) {
        guard let index = plan.items.firstIndex(where: { $0.id == id }) else { return }
        removed.append((plan.items.remove(at: index), index))
        save()
    }

    /// Puts back everything deleted, latest first, each where it was.
    public mutating func undo() {
        guard canUndo else { return }
        for removal in removed.reversed() {
            plan.items.insert(removal.item, at: min(removal.index, plan.items.count))
        }
        removed = []
        save()
    }

    /// Ends the chance to undo.
    public mutating func commitRemovals() {
        removed = []
    }

    /// Tries again a change that could not be written, and does nothing otherwise.
    public mutating func retrySave() {
        guard trouble == .notSaved else { return }
        save()
    }

    /// A damaged file set aside is news once; what stops saving stays said.
    public mutating func forgetSetAside() {
        storage.forgetSetAside()
    }

    public mutating func dropOldDone(now: Date, calendar: Calendar) {
        let kept = plan.withoutOldDone(at: now, calendar: calendar)
        guard kept != plan else { return }
        plan = kept
        save()
    }

    private mutating func save() {
        storage.save(Saved(items: plan.items))
    }
}
