import Foundation
import Testing
@testable import NotchCore

private let tracked = "https://example.com/a?utm_source=x&id=7"
private let cleaned = "https://example.com/a?id=7"

/// A clipboard in memory. It counts what is asked of it.
@MainActor
final class FakeClipboard: Clipboard {
    private(set) var count = 1
    private(set) var item = ClipboardItem(entries: [])
    var isLink = true
    var denied = false
    var readRefused = false
    var writeFails = false
    var restoreFails = false
    var originalRefused = false
    private(set) var asked: [String] = []
    /// Runs inside the next call of that name, as something that happens while it is under way.
    var during: [String: () -> Void] = [:]

    func copy(_ text: String, also: [ClipboardItem.Entry] = []) {
        item = ClipboardItem(entries: [.init(type: "public.utf8-plain-text", data: Data(text.utf8))] + also)
        count += 1
    }

    /// A copy of anything, as one item.
    func put(_ entries: [ClipboardItem.Entry]) {
        item = ClipboardItem(entries: entries)
        count += 1
    }

    var text: String? { item.entries.first.map { String(decoding: $0.data, as: UTF8.self) } }

    private func note(_ name: String) {
        asked.append(name)
        during.removeValue(forKey: name)?()
    }

    func changeCount() -> Int {
        note("count")
        return count
    }

    func glance() async -> LinkWatch.Glance {
        // As the real one: the count first.
        let seen = count
        note("glance")
        return .init(changeCount: seen, itemCount: 1, types: item.entries.map(\.type))
    }

    func isAccessDenied() -> Bool {
        note("access")
        return denied
    }

    func looksLikeWebLink() async -> Bool {
        note("detect")
        return isLink
    }

    func readText() async -> String? {
        note("text")
        return readRefused ? nil : text
    }

    func original(limit: Int) async -> ClipboardItem? {
        note("original")
        return !originalRefused && item.entries.reduce(0) { $0 + $1.data.count } <= limit ? item : nil
    }

    /// A type that is there and is never given.
    var missing: String?
    private(set) var askedTypes: [String] = []

    /// By the same rules as the real one.
    func reading(wantsWhole: Bool) async -> ClipboardReading? {
        note("reading")
        guard !originalRefused else { return nil }
        let types = item.entries.map(\.type) + [missing].compactMap { $0 }
        return ClipboardContents.read(types, wantsWhole: wantsWhole) { type in
            askedTypes.append(type)
            return item.entries.first { $0.type == type }?.data
        }
    }

    func write(link: String) -> Int? {
        note("write")
        count += 1
        guard !writeFails else {
            item = ClipboardItem(entries: [])
            return nil
        }
        item = ClipboardItem(entries: [
            .init(type: "public.utf8-plain-text", data: Data(link.utf8)),
            .init(type: "public.url", data: Data(link.utf8)),
        ])
        return count
    }

    func write(_ item: ClipboardItem) -> Int? {
        note("restore")
        count += 1
        guard !restoreFails else {
            self.item = ClipboardItem(entries: [])
            return nil
        }
        self.item = item
        return count
    }

    func forgetCalls() { asked = [] }
}

@MainActor
private final class Rig {
    let clipboard = FakeClipboard()
    var now = Date(timeIntervalSinceReferenceDate: 0)
    var opened = 0
    var timers = 0
    var alerts: [UUID] = []
    var refused = false
    private(set) lazy var cleanup = ClipboardWatcher(
        open: { [unowned self] in
            opened += 1
            return clipboard
        },
        now: { [unowned self] in now },
        every: { [unowned self] _ in
            timers += 1
            return { [unowned self] in timers -= 1 }
        },
        cleaned: { [unowned self] in alerts.append($0) },
        refused: { [unowned self] in refused = $0 })

    /// On, with one tracked link copied and cleaned.
    func cleanOne(also: [ClipboardItem.Entry] = []) async -> UUID? {
        cleanup.setCleansLinks(true)
        clipboard.copy(tracked, also: also)
        await cleanup.look()
        return alerts.last
    }
}

/// The running side of link cleaning: when the clipboard is touched at all, in which order, and how
/// long the original is kept.
@MainActor
struct LinkCleanupTests {
    @Test func offMeansNoTimerAndNoClipboard() async {
        let rig = Rig()
        rig.clipboard.copy(tracked)
        rig.cleanup.setCleansLinks(false)
        rig.cleanup.set(.asleep, true)
        rig.cleanup.set(.asleep, false)
        rig.cleanup.refreshAccess()
        await rig.cleanup.look()
        rig.cleanup.restore(UUID())
        #expect(rig.opened == 0)
        #expect(rig.timers == 0)
        #expect(rig.clipboard.asked == [])
    }

    @Test func turningItOnLeavesWhatIsThere() async {
        let rig = Rig()
        rig.clipboard.copy(tracked)
        rig.cleanup.setCleansLinks(true)
        rig.cleanup.setCleansLinks(true)
        #expect(rig.timers == 1)
        rig.clipboard.forgetCalls()
        await rig.cleanup.look()
        #expect(rig.clipboard.asked == ["count"])
        #expect(rig.clipboard.text == tracked)
    }

    @Test func aCopiedLinkIsAskedAboutThenReadThenReplaced() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(tracked)
        rig.clipboard.forgetCalls()
        await rig.cleanup.look()
        let steps = rig.clipboard.asked.filter { $0 != "count" && $0 != "access" }
        #expect(steps == ["glance", "detect", "text", "original", "write"])
        #expect(rig.clipboard.text == cleaned)
        #expect(rig.alerts.count == 1)
        // Its own write is not news.
        rig.clipboard.forgetCalls()
        await rig.cleanup.look()
        #expect(rig.clipboard.asked == ["count"])
    }

    @Test func whatIsNotALinkIsNeverRead() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.isLink = false
        rig.clipboard.copy("shopping list")
        await rig.cleanup.look()
        #expect(!rig.clipboard.asked.contains("text"))
        #expect(rig.alerts == [])
    }

    @Test func aHiddenItemIsNotEvenAskedAbout() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(tracked, also: [.init(type: "org.nspasteboard.ConcealedType", data: Data())])
        await rig.cleanup.look()
        #expect(!rig.clipboard.asked.contains("detect"))
        #expect(!rig.clipboard.asked.contains("text"))
    }

    @Test func aLinkWithNothingToRemoveIsLeftWithItsOtherTypesUnread() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(cleaned)
        await rig.cleanup.look()
        #expect(!rig.clipboard.asked.contains("original"))
        #expect(!rig.clipboard.asked.contains("write"))
        #expect(rig.alerts == [])
    }

    @Test func anOriginalOverOneMegabyteIsNotCleaned() async {
        let rig = Rig()
        let big = ClipboardItem.Entry(type: "public.html", data: Data(count: ClipboardWatcher.largestOriginal))
        _ = await rig.cleanOne(also: [big])
        #expect(!rig.clipboard.asked.contains("write"))
        #expect(rig.clipboard.text == tracked)
        #expect(rig.alerts == [])
    }

    @Test(arguments: ["glance", "detect", "text", "original"])
    func aCopyMadeMeanwhileIsNeverOverwritten(step: String) async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(tracked)
        rig.clipboard.during[step] = { rig.clipboard.copy("something else") }
        await rig.cleanup.look()
        #expect(rig.clipboard.text == "something else")
        #expect(!rig.clipboard.asked.contains("write"))
    }

    @Test(arguments: ["glance", "detect", "text", "original"])
    func switchingOffMeanwhileStopsTheLook(step: String) async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(tracked)
        rig.clipboard.during[step] = { rig.cleanup.setCleansLinks(false) }
        await rig.cleanup.look()
        #expect(!rig.clipboard.asked.contains("write"))
        #expect(rig.alerts == [])
    }

    /// The new watch leaves what was there when it was turned on alone.
    @Test func switchingOffAndOnDuringALookGivesItUp() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(tracked)
        rig.clipboard.during["glance"] = {
            rig.cleanup.setCleansLinks(false)
            rig.cleanup.setCleansLinks(true)
        }
        await rig.cleanup.look()
        #expect(!rig.clipboard.asked.contains("detect"))
        #expect(rig.clipboard.text == tracked)
    }

    @Test func aFailedWritePutsTheOriginalBack() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(tracked)
        rig.clipboard.writeFails = true
        await rig.cleanup.look()
        #expect(rig.clipboard.text == tracked)
        #expect(rig.alerts == [])
    }

    @Test func aClickPutsTheOriginalBackWithEveryTypeOnce() async throws {
        let rig = Rig()
        let html = ClipboardItem.Entry(type: "public.html", data: Data("<a>x</a>".utf8))
        let id = try #require(await rig.cleanOne(also: [html]))
        rig.cleanup.restore(id)
        #expect(rig.clipboard.text == tracked)
        #expect(rig.clipboard.item.entries.map(\.type) == ["public.utf8-plain-text", "public.html"])
        #expect(rig.clipboard.item.entries.last == html)
        // Neither cleaned again nor restored twice.
        rig.clipboard.forgetCalls()
        await rig.cleanup.look()
        rig.cleanup.restore(id)
        #expect(rig.clipboard.asked == ["count"])
        #expect(rig.alerts.count == 1)
    }

    @Test func aClickAfterAnotherCopyDoesNothing() async throws {
        let rig = Rig()
        let id = try #require(await rig.cleanOne())
        rig.clipboard.copy("something else")
        rig.cleanup.restore(id)
        #expect(rig.clipboard.text == "something else")
        #expect(!rig.clipboard.asked.contains("restore"))
    }

    @Test func aClickOnAnEarlierAlertDoesNothing() async throws {
        let rig = Rig()
        let first = try #require(await rig.cleanOne())
        rig.clipboard.copy("https://example.com/b?fbclid=1")
        await rig.cleanup.look()
        rig.cleanup.restore(first)
        #expect(rig.clipboard.text == "https://example.com/b")
    }

    @Test(arguments: [(59.0, true), (60, false)])
    func theOriginalIsKeptForAMinute(seconds: Double, comesBack: Bool) async throws {
        let rig = Rig()
        let id = try #require(await rig.cleanOne())
        rig.now += seconds
        await rig.cleanup.look()
        rig.cleanup.restore(id)
        #expect(rig.clipboard.text == (comesBack ? tracked : cleaned))
    }

    @Test func switchingOffForgetsTheOriginal() async throws {
        let rig = Rig()
        let id = try #require(await rig.cleanOne())
        rig.cleanup.setCleansLinks(false)
        #expect(rig.timers == 0)
        #expect(!rig.cleanup.keepsOriginal)
        #expect(rig.cleanup.restorable == nil)
        rig.cleanup.setCleansLinks(true)
        #expect(rig.cleanup.restorable == nil)
        rig.clipboard.forgetCalls()
        rig.cleanup.restore(id)
        #expect(!rig.clipboard.asked.contains("write"))
        #expect(!rig.clipboard.asked.contains("restore"))
        #expect(rig.clipboard.text == cleaned)
    }

    /// What is on the clipboard when the switch goes back on is left alone, even when the read that
    /// began before the switch went off ends after it.
    @Test func switchingOffAndOnDuringTheReadGivesItUp() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.copy(tracked)
        rig.clipboard.during["original"] = {
            rig.cleanup.setCleansLinks(false)
            rig.cleanup.setCleansLinks(true)
        }
        await rig.cleanup.look()
        #expect(!rig.clipboard.asked.contains("write"))
        #expect(rig.clipboard.text == tracked)
        #expect(rig.alerts == [])
    }

    @Test func restorableIsTheLatestCleaningUntilAnotherCopy() async throws {
        let rig = Rig()
        let id = try #require(await rig.cleanOne())
        #expect(rig.cleanup.restorable == id)
        rig.clipboard.copy("something else")
        #expect(rig.cleanup.restorable == nil)
    }

    @Test func restorableEndsAfterAMinuteAndAfterARestore() async throws {
        let rig = Rig()
        let id = try #require(await rig.cleanOne())
        rig.now += 59
        #expect(rig.cleanup.restorable == id)
        rig.now += 1
        #expect(rig.cleanup.restorable == nil)

        let other = Rig()
        let otherID = try #require(await other.cleanOne())
        other.cleanup.restore(otherID)
        #expect(other.clipboard.text == tracked)
        #expect(other.cleanup.restorable == nil)
    }

    @Test(arguments: ClipboardWatcher.Away.allCases)
    func goingAwayStopsTheTimerAndForgetsTheOriginal(reason: ClipboardWatcher.Away) async throws {
        let rig = Rig()
        let id = try #require(await rig.cleanOne())
        rig.cleanup.set(reason, true)
        #expect(rig.timers == 0)
        #expect(!rig.cleanup.keepsOriginal)
        #expect(rig.cleanup.restorable == nil)
        rig.clipboard.forgetCalls()
        await rig.cleanup.look()
        #expect(rig.clipboard.asked == [])
        rig.cleanup.set(reason, false)
        #expect(rig.timers == 1)
        rig.cleanup.restore(id)
        #expect(rig.clipboard.text == cleaned)
    }

    @Test func wakingToALockedScreenStaysStopped() {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.cleanup.set(.asleep, true)
        rig.cleanup.set(.locked, true)
        rig.cleanup.set(.asleep, false)
        #expect(rig.timers == 0)
        rig.cleanup.set(.locked, false)
        #expect(rig.timers == 1)
    }

    @Test func whatWasCopiedWhileAwayIsLeftAlone() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.cleanup.set(.locked, true)
        rig.clipboard.copy(tracked)
        rig.cleanup.set(.locked, false)
        await rig.cleanup.look()
        #expect(rig.clipboard.text == tracked)
    }

    @Test func turnedOnWhileLockedReadsNothingUntilUnlocked() async {
        let rig = Rig()
        rig.cleanup.set(.locked, true)
        rig.cleanup.setCleansLinks(true)
        await rig.cleanup.look()
        #expect(rig.timers == 0)
        #expect(!rig.clipboard.asked.contains("count"))
        rig.cleanup.set(.locked, false)
        #expect(rig.timers == 1)
    }

    @Test func refusalIsSaidAndTakenBack() async {
        let rig = Rig()
        rig.clipboard.denied = true
        rig.cleanup.setCleansLinks(true)
        #expect(rig.refused)
        rig.clipboard.denied = false
        rig.cleanup.refreshAccess()
        #expect(!rig.refused)
        rig.clipboard.denied = true
        rig.clipboard.readRefused = true
        rig.clipboard.copy(tracked)
        await rig.cleanup.look()
        #expect(rig.refused)
        #expect(!rig.clipboard.asked.contains("write"))
        rig.cleanup.setCleansLinks(false)
        #expect(!rig.refused)
    }

    @Test func accessIsNotAskedAboutWhileNothingChanges() async {
        let rig = Rig()
        rig.cleanup.setCleansLinks(true)
        rig.clipboard.forgetCalls()
        await rig.cleanup.look()
        await rig.cleanup.look()
        #expect(rig.clipboard.asked == ["count", "count"])
    }
}
