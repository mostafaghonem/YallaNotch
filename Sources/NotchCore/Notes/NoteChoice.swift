/// Which note shows after the list of notes has changed. Lists are in the order of the chips.
public enum NoteChoice {
    /// The chosen note while it is there. Otherwise the one that took its place: the next one left,
    /// else the one before. With no trace of it, the newest. Nil when there are no notes.
    public static func after(_ chosen: Note.ID?, from old: [Note.ID], to new: [Note.ID]) -> Note.ID? {
        if let chosen, new.contains(chosen) { return chosen }
        guard let chosen, let index = old.firstIndex(of: chosen) else { return new.last }
        let left = Set(new)
        return old[index...].first(where: left.contains) ?? old[..<index].last(where: left.contains)
    }

    /// After an undo, a note that came back: the one deleted last when it did.
    public static func afterUndo(
        _ chosen: Note.ID?, deletedLast: Note.ID?, from old: [Note.ID], to new: [Note.ID]
    ) -> Note.ID? {
        let had = Set(old)
        let back = new.filter { !had.contains($0) }
        if let deletedLast, back.contains(deletedLast) { return deletedLast }
        return back.first ?? after(chosen, from: old, to: new)
    }
}
