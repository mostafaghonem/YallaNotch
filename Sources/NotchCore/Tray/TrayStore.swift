import Foundation

/// The items on the tray, saved after every change. Without a folder it keeps them in memory only.
public struct TrayStore: Sendable {
    public static let capacity = 50

    public struct AddResult: Equatable, Sendable {
        public let added: Int
        /// New files that the tray had no room for.
        public let overflow: Int

        public init(added: Int, overflow: Int) {
            self.added = added
            self.overflow = overflow
        }
    }

    private struct Saved: Codable {
        var items: [TrayItem]
        var cleared: [TrayItem]
        var discarded: [TrayItem]
    }

    public private(set) var items: [TrayItem] = []
    /// Items whose file is not there now.
    public private(set) var missing: Set<UUID> = []
    /// Taken off by "Clear all", while it can still be undone.
    private var cleared: [TrayItem] = []
    /// Gone for good, their copies not deleted yet.
    private var discarded: [TrayItem] = []
    private let folder: TrayFolder?
    /// False after a saved file that could not be read, which must not be written over.
    private var canSave = true

    public init(folder: TrayFolder?) {
        self.folder = folder
    }

    public var canUndo: Bool { !cleared.isEmpty }
    public var isFull: Bool { items.count >= Self.capacity }
    public var presentItems: [TrayItem] { items.filter { !missing.contains($0.id) } }
    public var presentPaths: [String] { presentItems.map(\.path) }

    /// Reads the saved tray, and finishes what an earlier run left: by now nothing can be undone.
    public mutating func load() {
        guard let folder else { return }
        folder.clearStaging()
        let data: Data
        do {
            data = try Data(contentsOf: folder.manifest)
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            canSave = false
            return
        }
        guard let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            // Kept beside the next one, in place of any earlier damaged file. The copies stay.
            canSave = rename(folder.manifest.path, folder.damagedManifest.path) == 0
            return
        }
        items = saved.items
        discarded = saved.discarded + saved.cleared
        purge()
    }

    /// Adds what fits, in order. A file that is on the tray already is not added again.
    @discardableResult
    public mutating func add(_ new: [TrayItem]) -> AddResult {
        var added = 0
        var overflow = 0
        for item in new {
            if let index = items.firstIndex(where: { $0.path == item.path }) {
                items[index].bookmark = item.bookmark
                missing.remove(items[index].id)
            } else if isFull {
                overflow += 1
                // A copy made for this drop that nothing will ever list.
                if item.isOwnedCopy, !isListed(item.path) { folder?.delete(URL(fileURLWithPath: item.path)) }
            } else if let index = cleared.firstIndex(where: { $0.path == item.path }) {
                // The same file again: it keeps what it was, a copy of the tray's included.
                items.append(cleared.remove(at: index))
                added += 1
            } else {
                items.append(item)
                added += 1
            }
        }
        save()
        return AddResult(added: added, overflow: overflow)
    }

    /// Takes one item off. Only a copy of the tray's own leaves the disk with it.
    public mutating func remove(_ id: UUID, keeping inUse: [String] = []) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        discarded.append(items.remove(at: index))
        missing.remove(id)
        purge(keeping: inUse)
    }

    public mutating func clear() {
        cleared += items
        items = []
        save()
    }

    /// Puts back everything that was cleared, ahead of what was dropped since. The limit is for
    /// drops: undoing never leaves anything out.
    public mutating func undoClear() {
        items = cleared + items
        cleared = []
        save()
    }

    /// Ends the chance to undo.
    public mutating func commitClear(keeping inUse: [String] = []) {
        discarded += cleared
        cleared = []
        purge(keeping: inUse)
    }

    /// Deletes the copies of items that are gone for good, except those still being read.
    public mutating func purge(keeping inUse: [String] = []) {
        var waiting: [TrayItem] = []
        for item in discarded where item.isOwnedCopy && !isListed(item.path) {
            if inUse.contains(item.path) {
                waiting.append(item)
            } else {
                folder?.delete(URL(fileURLWithPath: item.path))
            }
        }
        discarded = waiting
        save()
    }

    public mutating func apply(_ resolutions: [TrayResolution]) {
        var changed = false
        for resolution in resolutions {
            let update = { (item: inout TrayItem) in
                guard item.id == resolution.id else { return }
                changed = changed || item.path != resolution.path || item.bookmark != resolution.bookmark
                item.bookmark = resolution.bookmark
                item.name = resolution.name
                item.path = resolution.path
            }
            for index in items.indices { update(&items[index]) }
            for index in cleared.indices { update(&cleared[index]) }
            if !items.contains(where: { $0.id == resolution.id }) { continue }
            if resolution.isMissing {
                missing.insert(resolution.id)
            } else {
                missing.remove(resolution.id)
            }
        }
        if changed { save() }
    }

    private func isListed(_ path: String) -> Bool {
        items.contains { $0.path == path } || cleared.contains { $0.path == path }
    }

    private func save() {
        guard canSave, let folder else { return }
        let saved = Saved(items: items, cleared: cleared, discarded: discarded)
        guard let data = try? JSONEncoder().encode(saved) else { return }
        // A full disk leaves the last saved tray as it was.
        try? FileManager.default.createDirectory(at: folder.root, withIntermediateDirectories: true)
        try? data.write(to: folder.manifest, options: .atomic)
    }
}
