import AppKit
import NotchCore
import SwiftUI

/// Something the user should be told, until the next action or until the tab goes.
enum ClipboardNotice {
    case pinLimit, copyFailed
}

/// The clipboard history tab. The shared watcher holds the history; this holds what the tab shows
/// of it: the search, the card the keyboard is on, and the small pictures.
@Observable
final class ClipboardModule: NotchModule {
    let id = ModuleID.clipboard
    let tab: ModuleTab? = ModuleTab(symbol: "doc.on.clipboard", titleKey: "tab.title", table: "Clipboard", tint: .blue)

    /// How long "Copied" stays on a card.
    private static let copiedShows = Duration.seconds(1.2)

    var search = "" {
        didSet { focused = nil }
    }
    private(set) var hovered: UUID?
    /// The card the keyboard is on. Nil while the cards do not have the keyboard.
    private(set) var focused: UUID?
    private(set) var copied: UUID?
    private(set) var notice: ClipboardNotice?
    private(set) var isAskingToTurnOff = false
    private(set) var thumbnails: [UUID: CGImage] = [:]
    /// The order of the cards while "Copied" shows, so that the one clicked stays where it is.
    private var heldOrder: [UUID]?

    @ObservationIgnored let context: ModuleContext
    @ObservationIgnored private let clipboard: SharedClipboard
    /// Takes the keys while the cards have the keyboard.
    @ObservationIgnored weak var keyView: ClipboardKeyView?
    @ObservationIgnored private var observer: Task<Void, Never>?
    @ObservationIgnored private var settling: Task<Void, Never>?

    #if DEBUG
    /// Puts a fixed state on the tab, for snapshots, without a clipboard.
    struct Preview {
        var isOn = true
        var isRefused = false
        var history = ClipboardHistory()
        var canUndo = false
        var date = Date()
    }
    @ObservationIgnored private var fixed: Preview?
    #endif

    init(context: ModuleContext, clipboard: SharedClipboard) {
        self.context = context
        self.clipboard = clipboard
    }

    func makeTabView() -> AnyView {
        AnyView(ClipboardTabView(module: self))
    }

    func start() {
        clipboard.start()
        guard observer == nil else { return }
        let ids = Observations { [clipboard] in Set(clipboard.watcher.history.entries.map(\.id)) }
        observer = Task { [weak self] in
            for await ids in ids {
                self?.forget(allBut: ids)
            }
        }
    }

    func stop() {
        observer?.cancel()
        observer = nil
        leaveTab()
        clipboard.stop()
        forget(allBut: [])
    }

    func tabVisibilityChanged(_ visible: Bool) {
        if visible {
            // Back from System Settings, perhaps.
            clipboard.watcher.refreshAccess()
        } else {
            leaveTab()
        }
    }

    // MARK: - What shows

    var isOn: Bool {
        #if DEBUG
        if let fixed { return fixed.isOn }
        #endif
        return context.settings.keepsClipboard
    }

    var isRefused: Bool {
        #if DEBUG
        if let fixed { return fixed.isRefused }
        #endif
        return context.settings.clipboardAccessRefused
    }

    var history: ClipboardHistory {
        #if DEBUG
        if let fixed { return fixed.history }
        #endif
        return clipboard.watcher.history
    }

    var canUndo: Bool {
        #if DEBUG
        if let fixed { return fixed.canUndo }
        #endif
        return clipboard.watcher.canUndoClear
    }

    /// The date ages are counted to, when it is not the present.
    var fixedDate: Date? {
        #if DEBUG
        return fixed?.date
        #else
        return nil
        #endif
    }

    /// The cards, in order.
    var cards: [ClipboardEntry] {
        let found = history.matching(search, locale: context.l10n.locale)
        guard let heldOrder else { return found }
        let held = heldOrder.compactMap { id in found.first { $0.id == id } }
        return found.filter { !heldOrder.contains($0.id) } + held
    }

    /// How many copies there are, or while searching how many were found.
    var countText: String {
        ClipboardHistory.isSearch(search, locale: context.l10n.locale)
            ? context.l10n("found", table: "Clipboard", cards.count)
            : context.l10n("count", table: "Clipboard", history.entries.count)
    }

    // MARK: - Actions

    func turnOn() {
        context.settings.keepsClipboard = true
    }

    /// Asks first when there is something to lose.
    func turnOff() {
        notice = nil
        guard history.entries.isEmpty && !canUndo else {
            releaseFromCards()
            isAskingToTurnOff = true
            return
        }
        confirmTurnOff()
    }

    /// The watcher forgets the history when the setting changes.
    func confirmTurnOff() {
        releaseFromCards()
        leaveTab()
        context.settings.keepsClipboard = false
        forget(allBut: [])
    }

    func keepOn() {
        isAskingToTurnOff = false
    }

    func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")
        else { return }
        NSWorkspace.shared.open(url)
    }

    /// A click copies, and gives the keyboard back if the panel has it: the paste that follows is
    /// for the user's own app.
    func clicked(_ id: UUID) {
        copy(id)
        focused = nil
        releaseKeyboard(of: keyView?.window)
    }

    private func copy(_ id: UUID) {
        notice = nil
        let order = cards.map(\.id)
        guard clipboard.watcher.copy(id) else {
            notice = .copyFailed
            announce(text(of: .copyFailed))
            return
        }
        announce(context.l10n("copied", table: "Clipboard"))
        heldOrder = order
        copied = id
        settling?.cancel()
        settling = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.copiedShows)) != nil else { return }
            self?.copied = nil
            self?.heldOrder = nil
        }
    }

    /// VoiceOver does not otherwise say what only shows on the card or in the bar.
    private func announce(_ words: String) {
        NSAccessibility.post(
            element: NSApplication.shared, notification: .announcementRequested,
            userInfo: [
                .announcement: words,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
    }

    func togglePin(_ entry: ClipboardEntry) {
        notice = nil
        heldOrder = nil
        guard !clipboard.watcher.setPinned(entry.id, !entry.isPinned) else { return }
        notice = .pinLimit
        announce(text(of: .pinLimit))
    }

    func text(of notice: ClipboardNotice) -> String {
        switch notice {
        case .pinLimit: context.l10n("notice.pinLimit", table: "Clipboard", ClipboardHistory.mostPinned)
        case .copyFailed: context.l10n("notice.copyFailed", table: "Clipboard")
        }
    }

    func delete(_ id: UUID) {
        notice = nil
        hovered = nil
        if focused == id { focused = TrayFocus.after(removing: id, from: cards.map(\.id)) }
        clipboard.watcher.remove(id)
        if cards.isEmpty { releaseFromCards() }
    }

    func clear() {
        notice = nil
        heldOrder = nil
        focused = nil
        clipboard.watcher.clearHistory()
        if cards.isEmpty { releaseFromCards() }
    }

    func undo() {
        notice = nil
        clipboard.watcher.undoClear()
    }

    func hover(_ id: UUID, _ isOver: Bool) {
        if isOver {
            hovered = id
        } else if hovered == id {
            hovered = nil
        }
    }

    /// Return in the search field: the keyboard goes to the first card found.
    func focusFirst() {
        guard let first = cards.first, let keyView, let panel = keyView.window as? NotchPanel else { return }
        // After the field has dealt with the key.
        Task { [weak self] in
            if panel.makeFirstResponder(keyView) { self?.focused = first.id }
        }
    }

    // MARK: - Keyboard

    /// With no card to be on, the keys have nothing to do. The search field, if it has the
    /// keyboard, keeps it.
    private func releaseFromCards() {
        focused = nil
        guard let panel = keyView?.window as? NotchPanel, panel.firstResponder === keyView else { return }
        panel.releaseKeyboard()
    }

    func moveFocus(backwards: Bool) {
        focused = TrayFocus.step(from: focused, in: cards.map(\.id), backwards: backwards)
    }

    func copyFocused() {
        if let focused { clicked(focused) }
    }

    func deleteFocused() {
        if let focused { delete(focused) }
    }

    func focusLost() {
        focused = nil
    }

    // MARK: - Pictures

    /// Made once, at the size shown.
    func loadThumbnail(_ entry: ClipboardEntry, maxPixel: Int) async {
        guard entry.kind == .image, thumbnails[entry.id] == nil,
            let image = await ClipboardThumbnail.make(for: entry.content, maxPixel: maxPixel),
            // It may have gone while its picture was made.
            history.entries.contains(where: { $0.id == entry.id })
        else { return }
        thumbnails[entry.id] = image
    }

    // MARK: - Leaving

    /// What has gone from the history takes its picture with it.
    private func forget(allBut ids: Set<UUID>) {
        thumbnails = thumbnails.filter { ids.contains($0.key) }
    }

    /// Undo is over once the tab goes, and so is what was being searched or asked.
    private func leaveTab() {
        settling?.cancel()
        search = ""
        hovered = nil
        focused = nil
        copied = nil
        heldOrder = nil
        notice = nil
        isAskingToTurnOff = false
        clipboard.watcher.forgetCleared()
    }

    #if DEBUG
    func preview(
        _ state: Preview, search: String = "", hovered: UUID? = nil, focused: UUID? = nil, copied: UUID? = nil,
        notice: ClipboardNotice? = nil, asking: Bool = false, thumbnails: [UUID: CGImage] = [:]
    ) {
        fixed = state
        self.search = search
        self.hovered = hovered
        self.focused = focused
        self.copied = copied
        self.notice = notice
        isAskingToTurnOff = asking
        self.thumbnails = thumbnails
    }
    #endif
}
