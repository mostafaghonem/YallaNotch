import Foundation

/// The sticky notes, saved to one file. Every change is saved at once, except typing, which is
/// saved by `save()`, so that a key press does not write the file.
public struct NoteStore: Sendable {
    public typealias Trouble = SavedFile<[Note]>.Trouble
    public static let most = 30

    public private(set) var notes: [Note] = []
    /// Text typed since the last save.
    public private(set) var hasUnsavedText = false
    /// Deleted, and where each was, while that can still be undone. Latest last.
    private var removed: [(note: Note, index: Int)] = []
    private var storage: SavedFile<[Note]>

    public init(file: URL?) {
        storage = SavedFile(url: file)
    }

    public var trouble: Trouble? { storage.trouble }
    public var canAdd: Bool { notes.count < Self.most }
    public var canUndo: Bool { !removed.isEmpty }

    public mutating func load() {
        guard let loaded = storage.load() else { return }
        var seen = Set<Note.ID>()
        notes = loaded.map { note in
            guard seen.insert(note.id).inserted else {
                return Note(
                    text: note.text, colour: note.colour, createdAt: note.createdAt, changedAt: note.changedAt)
            }
            return note
        }
    }

    /// An empty note at the end, in the colour the fewest notes have. Nil when full. An empty last
    /// note is given back instead of a second empty one.
    @discardableResult
    public mutating func add(now: Date) -> Note.ID? {
        guard canAdd else { return nil }
        if let last = notes.last, last.title == nil { return last.id }
        let note = Note(text: "", colour: leastUsedColour(), createdAt: now, changedAt: now)
        notes.append(note)
        write()
        return note.id
    }

    /// Cut to `longestText` characters, never inside one. The same text changes nothing.
    public mutating func setText(_ text: String, of id: Note.ID, now: Date) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        // Characters are only counted when there could be too many: this runs at every key.
        let cut = text.utf8.count <= Note.longestText ? text : String(text.prefix(Note.longestText))
        guard notes[index].text != cut else { return }
        notes[index].text = cut
        notes[index].changedAt = now
        hasUnsavedText = true
    }

    public mutating func setColour(_ colour: NoteColour, of id: Note.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }), notes[index].colour != colour else { return }
        notes[index].colour = colour
        write()
    }

    public mutating func remove(_ id: Note.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        removed.append((notes.remove(at: index), index))
        write()
    }

    /// Puts back what was deleted, latest first, each where it was, as far as the limit allows.
    /// What does not fit stays for a later undo.
    public mutating func undo() {
        var restored = false
        while let removal = removed.last, canAdd {
            removed.removeLast()
            notes.insert(removal.note, at: min(removal.index, notes.count))
            restored = true
        }
        if restored { write() }
    }

    /// Ends the chance to undo.
    public mutating func commitRemovals() {
        removed = []
    }

    /// Drops notes with nothing to see in them, for when the tab closes. They cannot be undone.
    public mutating func dropEmpty() {
        let dropped = notes.indices.filter { notes[$0].title == nil }
        guard !dropped.isEmpty else { return }
        notes = notes.filter { $0.title != nil }
        // A note that was deleted goes back before the same note as before, even when notes before it are gone.
        for index in removed.indices {
            removed[index].index -= dropped.filter { $0 < removed[index].index }.count
        }
        write()
    }

    /// Saves the text typed since the last save. Nothing is written when there is nothing to save.
    public mutating func save() {
        guard hasUnsavedText else { return }
        write()
    }

    /// A damaged file set aside is news once; what stops saving stays said.
    public mutating func forgetSetAside() {
        storage.forgetSetAside()
    }

    private func leastUsedColour() -> NoteColour {
        NoteColour.allCases.min { uses($0) < uses($1) } ?? .yellow
    }

    private func uses(_ colour: NoteColour) -> Int {
        notes.count(where: { $0.colour == colour })
    }

    /// Writes everything, typed text included, so the text is saved too.
    private mutating func write() {
        storage.save(notes)
        hasUnsavedText = storage.trouble == .notSaved
    }
}
