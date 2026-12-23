import AppKit
import NotchCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Where on the surface a drag is.
enum TrayDropZone {
    case tray, airDrop
    /// Over the tray, or with promises over AirDrop, when there is no room: it is refused.
    case full
}

/// Something the user should be told, until the next action or until the tab goes.
enum TrayNotice {
    case full, receiveFailed, airDropFailed
}

@Observable
final class TrayModule: NotchModule {
    let id = ModuleID.tray
    let tab: ModuleTab? = ModuleTab(symbol: "tray", titleKey: "tab.title", table: "Tray", tint: .yellow)

    private(set) var store: TrayStore
    /// Set while a drag this tray accepts is over the surface.
    private(set) var dragZone: TrayDropZone?
    private(set) var notice: TrayNotice?
    private(set) var isAirDropAvailable = false
    private(set) var hoveredItem: UUID?
    /// The item the keyboard is on. Nil while the tray does not have the keyboard.
    private(set) var focusedItem: UUID?
    /// By path.
    private(set) var thumbnails: [String: NSImage] = [:]

    @ObservationIgnored let context: ModuleContext
    @ObservationIgnored private let folder: TrayFolder?
    @ObservationIgnored private let sharing: any AirDropSharing
    /// The AirDrop target's own view, which says where drops on it land.
    @ObservationIgnored weak var airDropArea: NSView?
    /// Takes the keys while the tray has the keyboard.
    @ObservationIgnored weak var keyView: TrayKeyView?
    /// The focused item's own view, which shows its menu.
    @ObservationIgnored weak var focusedHandle: TrayHandleView?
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
        return TrayFolder(root: support.appending(path: identifier).appending(path: "Tray"), usesTrash: true)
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
        focus(nil)
        store.commitRemovals(keeping: Array(shared.keys))
        // What is gone for good takes its picture with it.
        let paths = Set(store.items.map(\.path))
        thumbnails = thumbnails.filter { paths.contains($0.key) }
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
        hoveredItem = nil
        if focusedItem == id { focus(TrayFocus.after(removing: id, from: store.items.map(\.id))) }
        store.remove(id)
        if store.items.isEmpty { releaseKeyboard() }
    }

    func clearAll() {
        notice = nil
        store.clear()
        releaseKeyboard()
    }

    // MARK: - Keyboard

    /// A click on an item, which is the only way the tray takes the keyboard from the user's app.
    /// The panel gives it back when it closes.
    func clicked(_ id: UUID) {
        guard dragZone == nil, let keyView, let panel = keyView.window as? NotchPanel, panel.allowsKey else { return }
        panel.makeKey()
        if panel.makeFirstResponder(keyView) { focus(id) }
    }

    func focus(_ id: UUID?) {
        guard id != focusedItem else { return }
        focusedItem = id
        // The new item's view says which it is when it updates. Until then Return opens no menu,
        // rather than the old item's.
        focusedHandle = nil
    }

    func moveFocus(backwards: Bool) {
        focus(TrayFocus.step(from: focusedItem, in: store.items.map(\.id), backwards: backwards))
    }

    func removeFocused() {
        if let focusedItem { remove(focusedItem) }
    }

    func showFocusedMenu() {
        focusedHandle?.showMenu()
    }

    /// With nothing on the tray there is nothing for the keys to do.
    private func releaseKeyboard() {
        focus(nil)
        guard let panel = keyView?.window as? NotchPanel, panel.firstResponder === keyView else { return }
        panel.releaseKeyboard()
    }

    func undo() {
        notice = nil
        store.undo()
        Task { await refresh() }
    }

    func reveal(_ id: UUID) {
        Task {
            await resolve(store.items.filter { $0.id == id })
            guard let item = store.presentItems.first(where: { $0.id == id }) else { return }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
        }
    }

    /// Sends one item, or every item whose file is there.
    func sendByAirDrop(_ id: UUID? = nil) {
        notice = nil
        let chosen = store.items.filter { id == nil || $0.id == id }
        let ids = Set(chosen.map(\.id))
        Task {
            await resolve(chosen)
            share(store.presentItems.filter { ids.contains($0.id) }.map { URL(fileURLWithPath: $0.path) })
        }
    }

    private func refresh() async {
        await resolve(store.items)
        await loadThumbnails()
    }

    /// Finds files again: renamed, moved, deleted or returned.
    private func resolve(_ items: [TrayItem]) async {
        await withTaskGroup { group in
            // Each on its own, so that one slow volume holds up no other item.
            for item in items {
                group.addTask { await TrayWork.resolve(item) }
            }
            for await resolution in group {
                store.apply([resolution])
            }
        }
    }

    private func refreshIfVisible() {
        guard isTabVisible else { return }
        checkAirDrop()
        Task { await refresh() }
    }

    private func loadThumbnails() async {
        for item in store.presentItems where thumbnails[item.path] == nil && isTabVisible {
            guard let image = await TrayWork.thumbnail(path: item.path, side: TrayTabView.thumbnailSide)
            // It may have gone for good while its picture was made.
            else { continue }
            guard store.items.contains(where: { $0.path == item.path }) else { continue }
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
        if error == nil { context.postAlert(sentAlert(files: urls.count, now: Date())) }
        // Closing the window is the user's choice, not a failure.
        if let error, (error as? CocoaError)?.code != .userCancelled { notice = .airDropFailed }
    }

    /// How many, never which.
    func sentAlert(files count: Int, now: Date) -> NotchAlert {
        NotchAlert(
            kind: .airDropSent, symbol: "dot.radiowaves.left.and.right",
            message: context.l10n("alert.airDropSent", table: "Tray"),
            trailing: context.l10n("alert.files", table: "Tray", count), tint: .neutral, createdAt: now,
            tab: .tray, marksDone: true)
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

    /// A drag of files is over `zone`, or nil where there is nothing to say about it.
    func dragMoved(to zone: TrayDropZone?) {
        // Only a drag that can still be dropped holds the surface open.
        let holds = zone == .tray || zone == .airDrop
        if holds && dragZone != zone { begin(.incomingDrag) }
        if !holds { end(.incomingDrag) }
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
            // Refused before it gets here.
            case .full: break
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
    /// AppKit wants one destination for all the promises of a drag, and wants them called in here,
    /// before the drop returns.
    private func receive(_ promises: [NSFilePromiseReceiver], on zone: TrayDropZone) {
        guard !promises.isEmpty else { return }
        guard let folder, let staging = try? folder.makeStaging() else {
            notice = .receiveFailed
            return
        }
        let drop = PromisedDrop(staging: staging, zone: zone)
        for promise in promises {
            // Called on the queue, once for each file.
            promise.receivePromisedFiles(atDestination: staging, options: [:], operationQueue: promiseQueue) {
                @Sendable [weak self] url, error in
                let adopted = error == nil ? folder.adopt(url) : nil
                let item = adopted.flatMap { try? TrayBookmark.item(for: $0, isOwnedCopy: true, addedAt: Date()) }
                // A copy that cannot be listed is not left behind either.
                if item == nil, let adopted { folder.delete(adopted) }
                Task { @MainActor in
                    self?.received(item, of: drop)
                }
            }
            // Known only once the files are called in. The callbacks above reach the main actor later.
            drop.batch.expect(fileCount: promise.fileNames.count)
        }
    }

    private func received(_ item: TrayItem?, of drop: PromisedDrop) {
        // Listed as it arrives, so that one file that never comes does not hold back the others.
        if let item {
            add([item])
            Task { await loadThumbnails() }
        } else {
            notice = .receiveFailed
        }
        switch drop.batch.receive(item) {
        case .waiting:
            break
        case .finished(let items, let failed):
            // A failed or cancelled promise leaves nothing behind.
            if failed {
                folder?.discardStaging(drop.staging)
            } else {
                folder?.closeStaging(drop.staging)
            }
            send(items, droppedOn: drop.zone)
        case .extra:
            send(item.map { [$0] } ?? [], droppedOn: drop.zone)
        }
    }

    /// One AirDrop window for the whole drop, with what the tray had room for.
    private func send(_ items: [TrayItem], droppedOn zone: TrayDropZone) {
        guard zone == .airDrop else { return }
        let listed = Set(store.items.map(\.id))
        share(items.filter { listed.contains($0.id) }.map { URL(fileURLWithPath: $0.path) })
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
        dragZone: TrayDropZone? = nil, notice: TrayNotice? = nil, airDrop: Bool = true, hovered: UUID? = nil,
        removed: UUID? = nil, focused: UUID? = nil
    ) {
        store.add(items)
        store.apply(items.filter { missing.contains($0.id) }.map {
            TrayResolution(id: $0.id, bookmark: $0.bookmark, name: $0.name, path: $0.path, isMissing: true)
        })
        if let removed { store.remove(removed) }
        if cleared { store.clear() }
        self.thumbnails = thumbnails
        self.dragZone = dragZone
        self.notice = notice
        isAirDropAvailable = airDrop
        hoveredItem = hovered
        focusedItem = focused
    }
    #endif
}

private final class PromisedDrop {
    let staging: URL
    let zone: TrayDropZone
    var batch = TrayPromiseBatch()

    init(staging: URL, zone: TrayDropZone) {
        self.staging = staging
        self.zone = zone
    }
}
