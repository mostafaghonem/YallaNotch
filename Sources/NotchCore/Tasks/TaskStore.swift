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

    private struct Saved: Codable {
        var items: [TaskItem]
    }

    public private(set) var plan = TaskPlan(items: [])
    public private(set) var trouble: Trouble?
    /// Deleted, and where each was, while that can still be undone. Latest last.
    private var removed: [(item: TaskItem, index: Int)] = []
    private let file: URL?
    private var canSave = true

    public init(file: URL?) {
        self.file = file
    }

    public var canUndo: Bool { !removed.isEmpty }

    public mutating func load(now: Date, calendar: Calendar) {
        guard let file else { return }
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            giveUp()
            return
        }
        guard let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            if setAside(file) { trouble = .setAside } else { giveUp() }
            return
        }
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

    /// A damaged file set aside is news once; what stops saving stays said.
    public mutating func forgetSetAside() {
        if trouble == .setAside { trouble = nil }
    }

    public mutating func dropOldDone(now: Date, calendar: Calendar) {
        let kept = plan.withoutOldDone(at: now, calendar: calendar)
        guard kept != plan else { return }
        plan = kept
        save()
    }

    private mutating func giveUp() {
        canSave = false
        trouble = .unreadable
    }

    /// Moves a damaged file to a name that is free, so that none set aside before is lost.
    private func setAside(_ file: URL) -> Bool {
        let folder = file.deletingLastPathComponent()
        let name = file.deletingPathExtension().lastPathComponent
        for number in 1...100 {
            let suffix = number == 1 ? "" : "-\(number)"
            let target = folder.appending(path: "\(name).damaged\(suffix).\(file.pathExtension)")
            // Fails when the target is taken.
            if (try? FileManager.default.moveItem(at: file, to: target)) != nil { return true }
        }
        return false
    }

    private mutating func save() {
        guard canSave, let file else { return }
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Saved(items: plan.items)).write(to: file, options: .atomic)
            if trouble == .notSaved { trouble = nil }
        } catch {
            trouble = .notSaved
        }
    }
}
