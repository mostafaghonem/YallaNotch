import Foundation
import Observation

/// The one watcher of the clipboard, for link cleaning and for the history: when it is looked at,
/// what is read, and everything the app itself writes to it. It runs only while one of the two is on.
/// `LinkWatch` decides which changes may be cleaned, `CopyFilter` which may be kept.
@MainActor @Observable
public final class ClipboardWatcher {
    /// Why nothing is looked at for now. Each comes and goes on its own.
    public enum Away: CaseIterable, Sendable {
        case asleep, displayAsleep, locked, userSwitched
    }

    /// Ends what `every` started.
    public typealias Cancel = @MainActor () -> Void

    /// An original larger than this many bytes is not cleaned away.
    public static let largestOriginal = 1_000_000
    /// How long an original is kept at most.
    public static let longestKept: TimeInterval = 60

    private struct Kept {
        let id: UUID
        let item: ClipboardItem
        let since: Date
        /// The history took the cleaned link, so undoing gives it the original.
        var isInHistory = false
    }

    /// One of the two that the watcher serves.
    private struct Use {
        var isOn = false
        /// Goes up when switched off, so that a look which was waiting gives up its part.
        var run = 0
        /// The count when switched on while already watching: what was there is left alone.
        var leftAlone: Int?
    }

    /// The copies kept since the history was switched on. Held in memory only.
    public private(set) var history = ClipboardHistory()
    /// What the last "Clear" removed, while it can still be undone.
    private var cleared: [ClipboardEntry] = []

    @ObservationIgnored private let open: () -> any Clipboard
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let every: (@escaping @MainActor () -> Void) -> Cancel
    @ObservationIgnored private let cleaned: (UUID) -> Void
    @ObservationIgnored private let refused: (Bool) -> Void

    /// Nil while both are off: then there is no clipboard to touch.
    @ObservationIgnored private var clipboard: (any Clipboard)?
    @ObservationIgnored private var cleaning = Use()
    @ObservationIgnored private var keeping = Use()
    @ObservationIgnored private var away: Set<Away> = []
    /// Nil while off or away.
    @ObservationIgnored private var watch: LinkWatch?
    @ObservationIgnored private var lastCount = 0
    @ObservationIgnored private var cancelTimer: Cancel?
    @ObservationIgnored private var kept: Kept?
    @ObservationIgnored private var isLooking = false
    /// Goes up at every stop, so that a look which was waiting knows to give up.
    @ObservationIgnored private var run = 0
    /// How often the app has written to the clipboard.
    @ObservationIgnored private var writes = 0

    /// `every` calls its argument about once a second until cancelled. `cleaned` is told the id
    /// under which `restore` will bring the original back.
    public init(
        open: @escaping () -> any Clipboard, now: @escaping () -> Date,
        every: @escaping (@escaping @MainActor () -> Void) -> Cancel,
        cleaned: @escaping (UUID) -> Void, refused: @escaping (Bool) -> Void
    ) {
        self.open = open
        self.now = now
        self.every = every
        self.cleaned = cleaned
        self.refused = refused
    }

    // MARK: - What is on

    public func setCleansLinks(_ on: Bool) {
        guard on != cleaning.isOn else { return }
        set(&cleaning, on: on)
        if !on { kept = nil }
        startOrStop()
    }

    /// Switching off forgets everything.
    public func setKeepsHistory(_ on: Bool) {
        guard on != keeping.isOn else { return }
        set(&keeping, on: on)
        if !on {
            kept?.isInHistory = false
            history = ClipboardHistory()
            cleared = []
        }
        startOrStop()
    }

    public func set(_ reason: Away, _ isAway: Bool) {
        if isAway { away.insert(reason) } else { away.remove(reason) }
        if away.isEmpty { resume() } else { halt() }
    }

    /// The user may have changed the answer in System Settings.
    public func refreshAccess() {
        guard let clipboard else { return }
        refused(clipboard.isAccessDenied())
    }

    // MARK: - Looking

    /// One turn of the timer.
    public func look() async {
        guard let clipboard, watch != nil, !isLooking else { return }
        let count = clipboard.changeCount()
        forgetIfOver(count: count)
        guard count != lastCount else { return }
        lastCount = count
        refreshAccess()
        isLooking = true
        defer { isLooking = false }
        let run = run
        let writes = writes
        let cleaningRun = cleaning.run
        let keepingRun = keeping.run
        let glance = await clipboard.glance()
        // A look from before a stop must not tell the new watch anything. One that the app has written
        // during may show that write, which is not a copy.
        guard run == self.run, writes == self.writes else { return }
        // The glance may be of a later copy than the count: the next turn must not take it again.
        lastCount = glance.changeCount
        let mayClean = watch?.shouldLook(at: glance) == true && serves(cleaning, cleaningRun, glance.changeCount)
        if serves(keeping, keepingRun, glance.changeCount), CopyFilter.allows(glance) {
            await take(clipboard, count: glance.changeCount, mayClean: mayClean, run: run, keepingRun: keepingRun)
        } else if mayClean {
            await clean(clipboard, count: glance.changeCount, run: run, cleaningRun: cleaningRun)
        }
    }

    /// Link cleaning alone. In this order and no other: macOS is asked what it is, only then is it
    /// read, and only when there is something to remove is the rest of it taken and the link
    /// replaced. After every wait the switch and the count are checked again.
    private func clean(_ clipboard: any Clipboard, count: Int, run: Int, cleaningRun: Int) async {
        var goesOn: Bool { run == self.run && cleaningRun == cleaning.run }
        guard await clipboard.looksLikeWebLink(), goesOn, clipboard.changeCount() == count else { return }
        guard let text = await clipboard.readText() else {
            if goesOn { refreshAccess() }
            return
        }
        guard goesOn,
            watch?.replacement(for: text, readAt: count, now: clipboard.changeCount()) != nil,
            let original = await clipboard.original(limit: Self.largestOriginal),
            goesOn,
            let link = watch?.replacement(for: text, readAt: count, now: clipboard.changeCount())
        else { return }
        replace(original, with: link, on: clipboard)
    }

    /// With the history on, the copy is read once, whole, and given to both. A link is cleaned
    /// first, and the history takes what is then on the clipboard.
    private func take(
        _ clipboard: any Clipboard, count: Int, mayClean: Bool, run: Int, keepingRun: Int
    ) async {
        let cleaningRun = cleaning.run
        var isLink = false
        if mayClean {
            isLink = await clipboard.looksLikeWebLink()
        }
        // Read only what is still the copy that was filtered, and only while someone wants it.
        guard run == self.run, clipboard.changeCount() == count,
            keepingRun == keeping.run || (isLink && cleaningRun == cleaning.run)
        else { return }
        let reading = await clipboard.reading(limit: CopyFilter.longestEntry)
        // Changed in between: nothing is taken from a mixture.
        guard run == self.run, clipboard.changeCount() == count else { return }
        guard let reading else {
            refreshAccess()
            return
        }
        let item = reading.item
        var written: ClipboardItem?
        if isLink, cleaningRun == cleaning.run, reading.isWhole, item.size <= Self.largestOriginal,
            let text = ClipboardEntry.text(in: item),
            let link = watch?.replacement(for: text, readAt: count, now: clipboard.changeCount())
        {
            written = replace(item, with: link, on: clipboard)
        }
        // The cleaned link is short. What was read may be large, so it is decoded elsewhere.
        let entry: ClipboardEntry?
        if let written {
            entry = ClipboardEntry(content: written, copiedAt: now())
        } else {
            entry = await Self.entry(item, at: now())
        }
        guard run == self.run, keepingRun == keeping.run, let entry else { return }
        if history.add(entry), written != nil {
            kept?.isInHistory = true
        }
    }

    @concurrent
    private nonisolated static func entry(_ item: ClipboardItem, at date: Date) async -> ClipboardEntry? {
        ClipboardEntry(content: item, copiedAt: date)
    }

    // MARK: - What the app writes

    /// Puts the cleaned link in the place of `original`. What it wrote, or nil when it could not.
    @discardableResult
    private func replace(_ original: ClipboardItem, with link: String, on clipboard: any Clipboard) -> ClipboardItem? {
        guard let written = clipboard.write(link: link) else {
            // Writing begins by clearing, so the original goes back.
            if let back = clipboard.write(original) { wrote(back) }
            return nil
        }
        writes += 1
        watch?.didReplace(changeCount: written)
        lastCount = written
        let id = UUID()
        kept = Kept(id: id, item: original, since: now())
        cleaned(id)
        let data = Data(link.utf8)
        return ClipboardItem(entries: [
            .init(type: "public.utf8-plain-text", data: data), .init(type: "public.url", data: data),
        ])
    }

    /// The app's own writes are never taken as a new copy.
    private func wrote(_ count: Int) {
        writes += 1
        watch?.didRestore(changeCount: count)
        lastCount = count
    }

    /// The latest cleaning, while its original can still come back.
    public var restorable: UUID? {
        guard let clipboard, let kept, watch?.canRestore(changeCount: clipboard.changeCount()) == true,
            now().timeIntervalSince(kept.since) < Self.longestKept
        else { return nil }
        return kept.id
    }

    /// Whether an original is still kept, whether or not it can still be restored. For the tests.
    var keepsOriginal: Bool { kept != nil }

    /// Puts the original back, if `id` is the latest cleaning and nothing has been copied since.
    public func restore(_ id: UUID) {
        guard let clipboard, kept?.id == id else { return }
        forgetIfOver(count: clipboard.changeCount())
        guard let original = kept?.item, let isInHistory = kept?.isInHistory else { return }
        kept = nil
        guard let written = clipboard.write(original) else { return }
        wrote(written)
        // It takes the place of the cleaned one, as the newest.
        if isInHistory, let entry = ClipboardEntry(content: original, copiedAt: now()) {
            history.add(entry)
        }
    }

    /// Puts an entry of the history back on the clipboard. False when it could not be written.
    @discardableResult
    public func copy(_ id: ClipboardEntry.ID) -> Bool {
        guard let clipboard, let entry = history.entries.first(where: { $0.id == id }) else { return false }
        kept = nil
        guard let written = clipboard.write(entry.content) else {
            wrote(clipboard.changeCount())
            return false
        }
        wrote(written)
        history.noteUsed(id, at: now())
        return true
    }

    // MARK: - The history

    public func remove(_ id: ClipboardEntry.ID) {
        history.remove(id)
    }

    /// False when too many are pinned already.
    @discardableResult
    public func setPinned(_ id: ClipboardEntry.ID, _ pinned: Bool) -> Bool {
        history.setPinned(id, pinned)
    }

    /// Everything that is not pinned.
    public func clearHistory() {
        let removed = history.entries.filter { !$0.isPinned }
        guard !removed.isEmpty else { return }
        cleared = removed
        history.clear()
    }

    public var canUndoClear: Bool { !cleared.isEmpty }

    public func undoClear() {
        history.restore(cleared)
        cleared = []
    }

    /// The tab has closed: what was cleared is gone for good.
    public func forgetCleared() {
        cleared = []
    }

    // MARK: - Starting and stopping

    private func set(_ use: inout Use, on: Bool) {
        use.isOn = on
        if on {
            use.leftAlone = watch == nil ? nil : clipboard?.changeCount()
        } else {
            use.run += 1
        }
    }

    private func serves(_ use: Use, _ run: Int, _ count: Int) -> Bool {
        use.isOn && use.run == run && use.leftAlone != count
    }

    private func startOrStop() {
        let isWanted = cleaning.isOn || keeping.isOn
        if isWanted, clipboard == nil {
            clipboard = open()
            refreshAccess()
            resume()
        } else if !isWanted, clipboard != nil {
            halt()
            clipboard = nil
            refused(false)
        }
    }

    private func forgetIfOver(count: Int) {
        guard let kept else { return }
        if watch?.canRestore(changeCount: count) != true || now().timeIntervalSince(kept.since) >= Self.longestKept {
            self.kept = nil
        }
    }

    /// Starts from what is on the clipboard now, which is left alone.
    private func resume() {
        guard let clipboard, away.isEmpty, watch == nil else { return }
        lastCount = clipboard.changeCount()
        watch = LinkWatch(changeCount: lastCount)
        cancelTimer = every { [weak self] in
            Task { await self?.look() }
        }
    }

    private func halt() {
        run += 1
        cancelTimer?()
        cancelTimer = nil
        watch = nil
        kept = nil
    }
}
