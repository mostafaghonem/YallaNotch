import AppKit
import NotchCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Where on the surface a drag is.
enum TrayDropZone {
    case tray, airDrop
}

/// Something the user should be told, until the next action or until the tab goes.
enum TrayNotice {
    case full, receiveFailed, airDropFailed
}

@Observable
final class TrayModule: NotchModule {
    let id = ModuleID.tray
    let tab: ModuleTab? = ModuleTab(symbol: "tray", titleKey: "tab.title", table: "Tray")

    private(set) var store: TrayStore
    /// Set while a drag this tray accepts is over the surface.
    private(set) var dragZone: TrayDropZone?
    private(set) var notice: TrayNotice?
    private(set) var isAirDropAvailable = false
    private(set) var hoveredItem: UUID?
    /// By path.
    private(set) var thumbnails: [String: NSImage] = [:]

    @ObservationIgnored let context: ModuleContext
    @ObservationIgnored private let folder: TrayFolder?
    @ObservationIgnored private let sharing: any AirDropSharing
    /// The AirDrop target's own view, which says where drops on it land.
    @ObservationIgnored weak var airDropArea: NSView?
    @ObservationIgnored private(set) lazy var dragSource = TrayDragSource { [weak self] in
        self?.end(.outgoingDrag)
    }
    @ObservationIgnored private var pin = TrayPin()
    /// Files an open AirDrop window is reading, with how many windows read each.
    @ObservationIgnored private var shared: [String: Int] = [:]
    @ObservationIgnored private var isTabVisible = false
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private let promiseQueue = OperationQueue()

    /// Nothing is read from disk until `start()`.
    init(
        context: ModuleContext, folder: TrayFolder? = TrayModule.standardFolder,
        sharing: any AirDropSharing = SystemAirDrop()
    ) {
        self.context = context
        self.folder = folder
        self.sharing = sharing
        store = TrayStore(folder: folder)
    }

    /// `Application Support/<bundle id>/Tray`.
    static var standardFolder: TrayFolder? {
        guard let identifier = Bundle.main.bundleIdentifier,
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return TrayFolder(root: support.appending(path: identifier).appending(path: "Tray"))
    }

    var badge: Int? { store.items.isEmpty ? nil : store.items.count }

    var dropSurface: AnyView? { AnyView(TrayDropSurface(module: self)) }

    func makeTabView() -> AnyView {
        AnyView(TrayTabView(module: self))
    }

    func start() {
        store.load()
        let center = NSWorkspace.shared.notificationCenter
        // A volume that comes back brings its files back, and one that goes takes them.
        observe(center, NSWorkspace.didMountNotification) { $0.refreshIfVisible() }
        observe(center, NSWorkspace.didUnmountNotification) { $0.refreshIfVisible() }
        // The user has left the AirDrop window for another app: stop holding the surface open for it,
        // also in case it never reports back.
        observe(NotificationCenter.default, NSApplication.didResignActiveNotification) { $0.end(.airDrop) }
    }

    func stop() {
        observers.forEach { $0.cancel() }
        observers = []
        leaveTab()
    }

    func tabVisibilityChanged(_ visible: Bool) {
        isTabVisible = visible
        guard visible else {
            leaveTab()
            return
        }
        checkAirDrop()
        Task { await refresh() }
    }

    /// Undo is over once the tab goes, and Escape closes the surface even when it is pinned.
    private func leaveTab() {
        isTabVisible = false
        pin.releaseAll()
        context.setPinned(false)
        dragZone = nil
        notice = nil
        hoveredItem = nil
        store.commitClear(keeping: Array(shared.keys))
    }

    // MARK: - Items

    func hover(_ id: UUID, _ isOver: Bool) {
        if isOver {
            hoveredItem = id
        } else if hoveredItem == id {
            hoveredItem = nil
        }
    }

    func remove(_ id: UUID) {
        notice = nil
        store.remove(id, keeping: Array(shared.keys))
    }

    func clearAll() {
        notice = nil
        store.clear()
    }

    func undoClear() {
        notice = nil
        store.undoClear()
        Task { await refresh() }
    }

    func reveal(_ id: UUID) {
        Task {
            await refresh()
            guard let item = store.presentItems.first(where: { $0.id == id }) else { return }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
        }
    }

    /// Sends one item, or every item whose file is there.
    func sendByAirDrop(_ id: UUID? = nil) {
        notice = nil
        Task {
            await refresh()
            share(store.presentItems.filter { id == nil || $0.id == id }.map { URL(fileURLWithPath: $0.path) })
        }
    }

    /// Finds every file again: renamed, moved, deleted or returned.
    private func refresh() async {
        await withTaskGroup { group in
            // Each on its own, so that one slow volume holds up no other item.
            for item in store.items {
                group.addTask { await TrayWork.resolve(item) }
            }
            for await resolution in group {
                store.apply([resolution])
            }
        }
        await loadThumbnails()
    }

    private func refreshIfVisible() {
        guard isTabVisible else { return }
        checkAirDrop()
        Task { await refresh() }
    }

    private func loadThumbnails() async {
        for item in store.presentItems where thumbnails[item.path] == nil && isTabVisible {
            guard let image = await TrayWork.thumbnail(path: item.path, side: TrayTabView.thumbnailSide)
            else { continue }
            thumbnails[item.path] = NSImage(cgImage: image, size: NSSize(
                width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2))
        }
    }

    // MARK: - AirDrop

    private func checkAirDrop() {
        // Any file that exists will do: the question is whether AirDrop is on.
        isAirDropAvailable = sharing.canShare([Bundle.main.bundleURL])
    }

    private func share(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        // Before the window opens, so that it cannot close the surface.
        let session = begin(.airDrop)
        for url in urls { shared[url.path, default: 0] += 1 }
        sharing.share(urls) { [weak self] error in
            self?.shareEnded(session, urls: urls, error: error)
        }
    }

    private func shareEnded(_ session: TrayPin.Session, urls: [URL], error: Error?) {
        pin.end(session)
        context.setPinned(pin.isPinned)
        for url in urls {
            let count = shared[url.path, default: 1] - 1
            shared[url.path] = count > 0 ? count : nil
        }
        store.purge(keeping: Array(shared.keys))
        // Closing the window is the user's choice, not a failure.
        if let error, (error as? CocoaError)?.code != .userCancelled { notice = .airDropFailed }
    }

    // MARK: - Drags

    @discardableResult
    private func begin(_ reason: TrayPin.Reason) -> TrayPin.Session {
        let session = pin.begin(reason)
        context.setPinned(true)
        return session
    }

    private func end(_ reason: TrayPin.Reason) {
        pin.end(reason)
        context.setPinned(pin.isPinned)
    }

    func dragOutBegan() {
        begin(.outgoingDrag)
    }

    /// A drag this tray accepts is over `zone`, or nil where it takes nothing.
    func dragMoved(to zone: TrayDropZone?) {
        if dragZone == nil && zone != nil { begin(.incomingDrag) }
        dragZone = zone
    }

    /// Left, cancelled, failed or dropped.
    func dragEnded() {
        dragZone = nil
        end(.incomingDrag)
    }

    /// Takes the files and the promises of one drop.
    func drop(urls: [URL], promises: [NSFilePromiseReceiver], on zone: TrayDropZone) {
        notice = nil
        if !urls.isEmpty {
            switch zone {
            case .tray: Task { await park(urls) }
            // Sent from where they are, without going on the tray. After the drop has returned, so that
            // the app the files came from is not left waiting on the AirDrop window.
            case .airDrop: Task { share(urls) }
            }
        }
        receive(promises, on: zone)
    }

    private func park(_ urls: [URL]) async {
        let items = await TrayWork.items(for: urls, addedAt: Date())
        if items.count < urls.count { notice = .receiveFailed }
        add(items)
        await loadThumbnails()
    }

    private func add(_ items: [TrayItem]) {
        if store.add(items).overflow > 0 { notice = .full }
    }

    // MARK: - Promised files

    /// A promised file needs somewhere to be, so it goes on the tray wherever it was dropped.
    private func receive(_ promises: [NSFilePromiseReceiver], on zone: TrayDropZone) {
        for promise in promises {
            guard let folder, let staging = try? folder.makeStaging() else {
                notice = .receiveFailed
                continue
            }
            let batch = PromiseBatch()
            // Called on the queue, once for each file.
            promise.receivePromisedFiles(atDestination: staging, options: [:], operationQueue: promiseQueue) {
                @Sendable [weak self] url, error in
                let adopted = error == nil ? folder.adopt(url) : nil
                let item = adopted.flatMap { try? TrayBookmark.item(for: $0, isOwnedCopy: true, addedAt: Date()) }
                // A copy that cannot be listed is not left behind either.
                if item == nil, let adopted { folder.delete(adopted) }
                Task { @MainActor in
                    self?.received(item, of: batch, from: staging, on: zone)
                }
            }
            // Known only once the files are called in. The callbacks above reach the main actor later.
            batch.remaining = max(promise.fileNames.count, 1)
        }
    }

    private func received(_ item: TrayItem?, of batch: PromiseBatch, from staging: URL, on zone: TrayDropZone) {
        batch.remaining -= 1
        if let item {
            add([item])
            if zone == .airDrop, store.items.contains(where: { $0.id == item.id }) {
                share([URL(fileURLWithPath: item.path)])
            }
            Task { await loadThumbnails() }
        } else {
            batch.failed = true
            notice = .receiveFailed
        }
        guard batch.remaining <= 0 else { return }
        // A failed or cancelled promise leaves nothing behind.
        if batch.failed {
            folder?.discardStaging(staging)
        } else {
            folder?.closeStaging(staging)
        }
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, action: @escaping (TrayModule) -> Void
    ) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let self else { return }
                action(self)
            }
        })
    }

    #if DEBUG
    /// Puts a fixed state on the module, for snapshots.
    func preview(
        items: [TrayItem], missing: Set<UUID> = [], cleared: Bool = false, thumbnails: [String: NSImage] = [:],
        dragZone: TrayDropZone? = nil, notice: TrayNotice? = nil, airDrop: Bool = true, hovered: UUID? = nil
    ) {
        store.add(items)
        store.apply(items.filter { missing.contains($0.id) }.map {
            TrayResolution(id: $0.id, bookmark: $0.bookmark, name: $0.name, path: $0.path, isMissing: true)
        })
        if cleared { store.clear() }
        self.thumbnails = thumbnails
        self.dragZone = dragZone
        self.notice = notice
        isAirDropAvailable = airDrop
        hoveredItem = hovered
    }
    #endif
}

private final class PromiseBatch {
    var remaining = 0
    var failed = false
}
