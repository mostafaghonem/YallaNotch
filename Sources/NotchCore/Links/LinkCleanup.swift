import Foundation

/// Link cleaning while it runs: when the clipboard is looked at, and how long the original of a
/// cleaned link is kept. `LinkWatch` decides which changes count, `LinkCleaner` what a clean link is.
@MainActor
public final class LinkCleanup {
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
    }

    private let open: () -> any Clipboard
    private let now: () -> Date
    private let every: (@escaping @MainActor () -> Void) -> Cancel
    private let cleaned: (UUID) -> Void
    private let refused: (Bool) -> Void

    /// Nil while switched off: then there is no clipboard to touch.
    private var clipboard: (any Clipboard)?
    private var away: Set<Away> = []
    /// Nil while off or away.
    private var watch: LinkWatch?
    private var lastCount = 0
    private var cancelTimer: Cancel?
    private var kept: Kept?
    private var isLooking = false
    /// Goes up at every stop, so that a look which was waiting knows to give up.
    private var run = 0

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

    public func setOn(_ on: Bool) {
        guard on != (clipboard != nil) else { return }
        guard on else {
            halt()
            clipboard = nil
            refused(false)
            return
        }
        clipboard = open()
        refreshAccess()
        resume()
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
        let glance = await clipboard.glance()
        // A look from before a stop must not tell the new watch anything.
        guard run == self.run, watch?.shouldLook(at: glance) == true else { return }
        await clean(clipboard, count: glance.changeCount, run: run)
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
        guard let original = kept?.item else { return }
        kept = nil
        if let written = clipboard.write(original) {
            watch?.didRestore(changeCount: written)
            lastCount = written
        }
    }

    /// In this order and no other: macOS is asked what it is, only then is it read, and only when
    /// there is something to remove is the rest of it taken and the link replaced. After every
    /// wait the switch and the count are checked again.
    private func clean(_ clipboard: any Clipboard, count: Int, run: Int) async {
        guard await clipboard.looksLikeWebLink(), run == self.run, clipboard.changeCount() == count
        else { return }
        guard let text = await clipboard.readText() else {
            if run == self.run { refreshAccess() }
            return
        }
        guard run == self.run,
            watch?.replacement(for: text, readAt: count, now: clipboard.changeCount()) != nil,
            let original = await clipboard.original(limit: Self.largestOriginal),
            run == self.run,
            let link = watch?.replacement(for: text, readAt: count, now: clipboard.changeCount())
        else { return }
        guard let written = clipboard.write(link: link) else {
            // Writing begins by clearing, so the original goes back.
            if let back = clipboard.write(original) {
                watch?.didRestore(changeCount: back)
                lastCount = back
            }
            return
        }
        watch?.didReplace(changeCount: written)
        lastCount = written
        let id = UUID()
        kept = Kept(id: id, item: original, since: now())
        cleaned(id)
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
