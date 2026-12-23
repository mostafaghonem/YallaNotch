import AppKit
import NotchCore
import Observation
import SwiftUI

/// The sticky notes: which one shows, when typing is saved and what the buttons do.
@Observable
final class NotesModule: NotchModule {
    let id = ModuleID.notes
    let tab: ModuleTab? = ModuleTab(symbol: "note.text", titleKey: "tab.title", table: "Notes", tint: .yellow)

    private static let chosenKey = "notes.chosen"
    /// How long "Copied" stays said.
    private static let copiedFor: TimeInterval = 2

    private(set) var store: NoteStore
    private(set) var chosen: Note.ID?
    /// The editor is to take the keyboard, once. Only + asks for it.
    private(set) var wantsFocus = false
    /// Text was refused, as the note is full.
    private(set) var wasCut = false
    private(set) var hasCopied = false
    private(set) var isColourRowOpen = false

    @ObservationIgnored let context: ModuleContext
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let clock: () -> Date
    /// Opened only by the copy button, which is all that writes to it.
    @ObservationIgnored private let clipboard: () -> any Clipboard
    @ObservationIgnored private var delay = SaveDelay()
    @ObservationIgnored private var deletedLast: Note.ID?
    /// Deleted and still able to come back.
    @ObservationIgnored private var deleted: Set<Note.ID> = []
    @ObservationIgnored private let saving = DeadlineTask()
    @ObservationIgnored private let forgetting = DeadlineTask()

    /// Nothing is read from disk until `start()`.
    init(
        context: ModuleContext, file: URL? = NotesModule.standardFile, defaults: UserDefaults = .standard,
        clock: @escaping () -> Date = { Date() },
        clipboard: @escaping () -> any Clipboard = { SystemClipboard(name: .general) }
    ) {
        self.context = context
        self.defaults = defaults
        self.clock = clock
        self.clipboard = clipboard
        store = NoteStore(file: file)
    }

    /// `Application Support/<bundle id>/notes.json`.
    static var standardFile: URL? {
        guard let identifier = Bundle.main.bundleIdentifier,
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return support.appending(path: identifier).appending(path: "notes.json")
    }

    var note: Note? { store.notes.first { $0.id == chosen } }

    private var ids: [Note.ID] { store.notes.map(\.id) }

    /// The notes there are, and those an undo can bring back: the rest are gone for good.
    var kept: Set<Note.ID> { deleted.union(ids) }

    func makeTabView() -> AnyView {
        AnyView(NotesTabView(module: self))
    }

    func text(_ key: String) -> String {
        context.l10n(key, table: "Notes")
    }

    // MARK: - Life

    func start() {
        store.load()
        let last = defaults.string(forKey: Self.chosenKey).flatMap(UUID.init(uuidString:))
        chosen = NoteChoice.after(last, from: [], to: ids)
    }

    /// Also when the app quits, so that nothing typed is lost.
    func stop() {
        leaveTab()
    }

    func tabVisibilityChanged(_ visible: Bool) {
        if !visible { leaveTab() }
    }

    /// Undo and empty notes last as long as the tab.
    private func leaveTab() {
        save()
        store.commitRemovals()
        deletedLast = nil
        deleted = []
        let old = ids
        store.dropEmpty()
        show(NoteChoice.after(chosen, from: old, to: ids))
        store.forgetSetAside()
    }

    // MARK: - What the user does

    func choose(_ id: Note.ID) {
        save()
        show(id)
    }

    func add() {
        save()
        guard let id = store.add(now: clock()) else { return }
        show(id)
        wantsFocus = true
    }

    /// The editor has the keyboard.
    func focused() {
        wantsFocus = false
    }

    func setText(_ text: String, of id: Note.ID) {
        store.setText(text, of: id, now: clock())
        if wasCut && text.count < Note.longestText { wasCut = false }
        hasCopied = false
        guard store.hasUnsavedText else { return }
        delay.typed(now: clock())
        saving.schedule(delay.deadline) { [weak self] in
            self?.save()
        }
    }

    func noteWasCut() {
        wasCut = true
    }

    func save() {
        saving.cancel()
        delay.saved()
        store.save()
    }

    func toggleColourRow() {
        isColourRowOpen.toggle()
    }

    func setColour(_ colour: NoteColour) {
        guard let chosen else { return }
        store.setColour(colour, of: chosen)
        isColourRowOpen = false
    }

    func delete() {
        guard let id = chosen else { return }
        let old = ids
        store.remove(id)
        deletedLast = id
        deleted.insert(id)
        show(NoteChoice.after(id, from: old, to: ids))
        // The button that brings it back is new in the row, which VoiceOver does not notice.
        announce(text("announce.deleted"))
    }

    func undo() {
        let old = ids
        store.undo()
        show(NoteChoice.afterUndo(chosen, deletedLast: deletedLast, from: old, to: ids))
    }

    /// The whole note, as plain text.
    func copy() {
        guard let whole = note?.text, !whole.isEmpty else { return }
        let item = ClipboardItem(entries: [
            .init(type: NSPasteboard.PasteboardType.string.rawValue, data: Data(whole.utf8))
        ])
        guard clipboard().write(item) != nil else { return }
        hasCopied = true
        announce(text("copied"))
        forgetting.schedule(clock().addingTimeInterval(Self.copiedFor)) { [weak self] in
            self?.hasCopied = false
        }
    }

    private func announce(_ words: String) {
        NSAccessibility.post(
            element: NSApplication.shared, notification: .announcementRequested,
            userInfo: [.announcement: words, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    #if DEBUG
    /// Puts a state on the tab that only a key or a click can otherwise make, for snapshots.
    func preview(colourRow: Bool = false, cut: Bool = false, copied: Bool = false) {
        isColourRowOpen = colourRow
        wasCut = cut
        hasCopied = copied
    }
    #endif

    /// Another note shows: what was said about the last one goes.
    private func show(_ id: Note.ID?) {
        if let id { defaults.set(id.uuidString, forKey: Self.chosenKey) }
        chosen = id
        wantsFocus = false
        wasCut = false
        hasCopied = false
        isColourRowOpen = false
    }
}
