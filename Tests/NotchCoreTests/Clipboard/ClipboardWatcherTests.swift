import AppKit
import Foundation
import Testing
@testable import NotchCore

private let tracked = "https://example.com/a?utm_source=x&id=7"
private let cleaned = "https://example.com/a?id=7"

@MainActor
private final class Rig {
    let clipboard = FakeClipboard()
    var now = Date(timeIntervalSinceReferenceDate: 0)
    var opened = 0
    var timers = 0
    var alerts: [UUID] = []
    var refused = false
    private(set) lazy var watcher = ClipboardWatcher(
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

    /// Copies, lets a second pass and looks once.
    func copy(_ text: String, also: [ClipboardItem.Entry] = []) async {
        now += 1
        clipboard.copy(text, also: also)
        await watcher.look()
    }

    var texts: [String?] { watcher.history.entries.map(\.preview) }
    var steps: [String] { clipboard.asked.filter { $0 != "count" && $0 != "access" } }
}

private let picture = ClipboardItem.Entry(type: "public.png", data: Data([1, 2, 3]))

/// The history's side of the watcher, and what the two sides must not do to each other.
@MainActor
struct ClipboardWatcherTests {
    private func rig(cleans: Bool = false, keeps: Bool = true) -> Rig {
        let rig = Rig()
        rig.watcher.setCleansLinks(cleans)
        rig.watcher.setKeepsHistory(keeps)
        return rig
    }

    @Test func oneTimerAndOneClipboardForBothAndNoneWhenBothAreOff() {
        let rig = rig(cleans: true)
        #expect(rig.opened == 1)
        #expect(rig.timers == 1)
        rig.watcher.setCleansLinks(false)
        #expect(rig.timers == 1)
        rig.watcher.setKeepsHistory(false)
        #expect(rig.timers == 0)
        rig.watcher.setKeepsHistory(true)
        #expect(rig.opened == 2)
    }

    @Test func whatIsThereWhenSwitchedOnIsLeftAlone() async {
        let rig = Rig()
        rig.clipboard.copy("already there")
        rig.watcher.setKeepsHistory(true)
        await rig.watcher.look()
        #expect(rig.watcher.history.entries.isEmpty)
    }

    /// Copied just before the switch, and not yet seen.
    @Test func switchingOneOnLeavesAnUnseenCopyToTheOtherAlone() async {
        let history = rig(cleans: true, keeps: false)
        history.clipboard.copy(tracked)
        history.watcher.setKeepsHistory(true)
        await history.watcher.look()
        #expect(history.clipboard.text == cleaned)
        #expect(history.watcher.history.entries.isEmpty)

        let cleaning = rig()
        cleaning.clipboard.copy(tracked)
        cleaning.watcher.setCleansLinks(true)
        await cleaning.watcher.look()
        #expect(cleaning.clipboard.text == tracked)
        #expect(cleaning.texts == [tracked])
    }

    @Test func aCopyIsReadOnceAndKept() async {
        let rig = rig()
        await rig.copy("shopping list")
        #expect(rig.steps == ["glance", "reading"])
        #expect(rig.texts == ["shopping list"])
        await rig.watcher.look()
        #expect(rig.texts.count == 1)
    }

    @Test func aHiddenCopyIsNeverRead() async {
        let rig = rig(cleans: true)
        await rig.copy(tracked, also: [.init(type: "org.nspasteboard.ConcealedType", data: Data())])
        #expect(rig.steps == ["glance"])
        #expect(rig.watcher.history.entries.isEmpty)
    }

    @Test func aPictureWithTextIsKeptAndNeverCleaned() async {
        let rig = rig(cleans: true)
        await rig.copy(tracked, also: [picture])
        #expect(rig.steps == ["glance", "reading"])
        #expect(rig.texts == [tracked])
    }

    @Test func aCleanedLinkAppearsOnce() async {
        let rig = rig(cleans: true)
        await rig.copy(tracked)
        #expect(rig.steps == ["glance", "detect", "reading", "write"])
        #expect(rig.texts == [cleaned])
        #expect(rig.watcher.history.entries.first?.content.entries.map(\.type)
            == ["public.utf8-plain-text", "public.url"])
        await rig.watcher.look()
        #expect(rig.texts == [cleaned])
    }

    @Test func aLinkOverAMegabyteIsKeptAsItIs() async {
        let rig = rig(cleans: true)
        let big = ClipboardItem.Entry(type: "public.html", data: Data(count: ClipboardWatcher.largestOriginal))
        await rig.copy(tracked, also: [big])
        #expect(rig.steps == ["glance", "detect", "reading"])
        #expect(!rig.clipboard.asked.contains("write"))
        #expect(rig.texts == [tracked])
    }

    @Test func aFailedCleaningKeepsTheOriginalOnce() async {
        let rig = rig(cleans: true)
        rig.clipboard.writeFails = true
        await rig.copy(tracked)
        #expect(rig.texts == [tracked])
        await rig.watcher.look()
        #expect(rig.texts == [tracked])
    }

    @Test func undoingPutsTheOriginalInThePlaceOfTheCleanedOne() async throws {
        let rig = rig(cleans: true)
        await rig.copy("first")
        await rig.copy(tracked)
        rig.watcher.restore(try #require(rig.alerts.first))
        #expect(rig.texts == [tracked, "first"])
        await rig.watcher.look()
        #expect(rig.texts == [tracked, "first"])
        #expect(rig.alerts.count == 1)
    }

    @Test func aClickInTheHistoryWritesEveryTypeAndIsNoNewCopy() async throws {
        let rig = rig()
        let html = ClipboardItem.Entry(type: "public.html", data: Data("<b>first</b>".utf8))
        await rig.copy("first", also: [html])
        await rig.copy("second")
        let first = try #require(rig.watcher.history.entries.last)
        #expect(rig.watcher.copy(first.id))
        #expect(rig.clipboard.item == first.content)
        #expect(rig.texts == ["first", "second"])
        rig.clipboard.forgetCalls()
        await rig.watcher.look()
        #expect(rig.clipboard.asked == ["count"])
    }

    @Test func aTrackedLinkTakenFromTheHistoryIsNotCleaned() async throws {
        let rig = rig()
        await rig.copy(tracked)
        rig.watcher.setCleansLinks(true)
        #expect(rig.watcher.copy(try #require(rig.watcher.history.entries.first).id))
        await rig.watcher.look()
        #expect(rig.clipboard.text == tracked)
        #expect(rig.alerts.isEmpty)
    }

    @Test func aClickEndsTheUndoOfACleaning() async throws {
        let rig = rig(cleans: true)
        await rig.copy("first")
        await rig.copy(tracked)
        #expect(rig.watcher.copy(try #require(rig.watcher.history.entries.last).id))
        #expect(rig.watcher.restorable == nil)
        rig.watcher.restore(try #require(rig.alerts.first))
        #expect(rig.clipboard.text == "first")
    }

    @Test func aFailedClickIsSaidAndNothingMoves() async throws {
        let rig = rig()
        await rig.copy("first")
        await rig.copy(cleaned)
        let entry = try #require(rig.watcher.history.entries.first { $0.kind == .link })
        rig.clipboard.restoreFails = true
        #expect(!rig.watcher.copy(entry.id))
        await rig.watcher.look()
        #expect(rig.texts == [cleaned, "first"])
    }

    @Test(arguments: ["glance", "reading"])
    func aCopyMadeMeanwhileIsTakenOnItsOwnTurn(step: String) async {
        let rig = rig()
        rig.clipboard.during[step] = { rig.clipboard.copy("second") }
        await rig.copy("first")
        await rig.watcher.look()
        await rig.watcher.look()
        #expect(rig.texts == ["second"])
    }

    @Test(arguments: ["glance", "detect", "reading"])
    func switchingTheHistoryOffMeanwhileKeepsNothingAndStillCleans(step: String) async {
        let rig = rig(cleans: true)
        rig.clipboard.during[step] = { rig.watcher.setKeepsHistory(false) }
        await rig.copy(tracked)
        #expect(rig.watcher.history.entries.isEmpty)
        #expect(rig.clipboard.text == cleaned)
    }

    @Test(arguments: ["glance", "detect", "reading"])
    func offAndOnAgainMeanwhileKeepsNothing(step: String) async {
        let rig = rig(cleans: true)
        rig.clipboard.during[step] = {
            rig.watcher.setKeepsHistory(false)
            rig.watcher.setKeepsHistory(true)
        }
        await rig.copy(tracked)
        #expect(rig.watcher.history.entries.isEmpty)
    }

    @Test(arguments: ["glance", "detect", "reading"])
    func switchingCleaningOffMeanwhileStillKeepsTheCopy(step: String) async {
        let rig = rig(cleans: true)
        rig.clipboard.during[step] = { rig.watcher.setCleansLinks(false) }
        await rig.copy(tracked)
        #expect(rig.clipboard.text == tracked)
        #expect(rig.texts == [tracked])
    }

    @Test func aConcealedCopyMadeMeanwhileIsNeverRead() async {
        let rig = rig()
        rig.clipboard.during["glance"] = {
            rig.clipboard.copy("secret", also: [.init(type: "org.nspasteboard.ConcealedType", data: Data())])
        }
        await rig.copy("first")
        #expect(rig.steps == ["glance"])
        await rig.watcher.look()
        #expect(!rig.clipboard.asked.contains("reading"))
        #expect(rig.watcher.history.entries.isEmpty)
    }

    @Test func whatIsNoLinkIsNotReadOnceTheHistoryIsOff() async {
        let rig = rig(cleans: true)
        rig.clipboard.isLink = false
        rig.clipboard.during["detect"] = { rig.watcher.setKeepsHistory(false) }
        await rig.copy("a note")
        #expect(rig.steps == ["glance", "detect"])
    }

    @Test func aPictureIsReadOnceAndNeverAskedAbout() async {
        let rig = rig(cleans: true)
        rig.clipboard.put([picture])
        await rig.watcher.look()
        #expect(rig.steps == ["glance", "reading"])
        #expect(rig.watcher.history.entries.map(\.kind) == [.image])
    }

    @Test func aLinkReadOnlyInPartIsKeptAndNotCleaned() async {
        let rig = rig(cleans: true)
        rig.clipboard.missing = "com.example.never"
        await rig.copy(tracked)
        #expect(!rig.clipboard.asked.contains("write"))
        #expect(rig.texts == [tracked])
    }

    @Test(arguments: [false, true])
    func undoAddsNothingTheHistoryNeverHeld(offAndOnAgain: Bool) async throws {
        let rig = rig(cleans: true, keeps: offAndOnAgain)
        await rig.copy(tracked)
        rig.watcher.setKeepsHistory(false)
        rig.watcher.setKeepsHistory(true)
        rig.watcher.restore(try #require(rig.alerts.first))
        #expect(rig.clipboard.text == tracked)
        #expect(rig.watcher.history.entries.isEmpty)
    }

    @Test func onlyALinkForCleaningIsReadWhole() async {
        let unknown = ClipboardItem.Entry(type: "com.example.private", data: Data([9]))
        let rig = rig(cleans: true)
        rig.clipboard.isLink = false
        await rig.copy("a note", also: [unknown])
        #expect(rig.clipboard.askedTypes == ["public.utf8-plain-text"])
        #expect(rig.watcher.history.entries.first?.content.entries.map(\.type) == ["public.utf8-plain-text"])
        rig.clipboard.isLink = true
        await rig.copy(tracked, also: [unknown])
        #expect(rig.texts.first == cleaned)
        rig.watcher.restore(rig.alerts[0])
        #expect(rig.clipboard.item.entries.map(\.type) == ["public.utf8-plain-text", "com.example.private"])
        #expect(rig.clipboard.item.entries.last == unknown)
    }

    @Test func aTIFFIsKeptAndCopiedAgainAsAPNG() async throws {
        let rig = rig()
        rig.clipboard.put([.init(type: "public.tiff", data: try madeUpTIFF(width: 40, height: 20))])
        await rig.watcher.look()
        let entry = try #require(rig.watcher.history.entries.first)
        #expect(entry.content.entries.map(\.type) == ["public.png"])
        #expect(rig.watcher.copy(entry.id))
        #expect(rig.clipboard.item == entry.content)
    }

    @Test func goingAwayStopsButKeepsTheHistory() async {
        let rig = rig()
        await rig.copy("first")
        rig.watcher.set(.locked, true)
        #expect(rig.timers == 0)
        await rig.copy("while locked")
        rig.watcher.set(.locked, false)
        await rig.watcher.look()
        #expect(rig.texts == ["first"])
    }

    @Test func switchingOffForgetsEverything() async {
        let rig = rig()
        await rig.copy("first")
        rig.watcher.clearHistory()
        await rig.copy("second")
        rig.watcher.setKeepsHistory(false)
        #expect(rig.watcher.history.entries.isEmpty)
        #expect(!rig.watcher.canUndoClear)
    }

    @Test func clearKeepsThePinnedAndCanBeUndoneWithoutLosingNewCopies() async throws {
        let rig = rig()
        await rig.copy("first")
        await rig.copy("second")
        await rig.copy("kept")
        #expect(rig.watcher.setPinned(try #require(rig.watcher.history.entries.first).id, true))
        rig.watcher.clearHistory()
        #expect(rig.texts == ["kept"])
        #expect(rig.watcher.canUndoClear)
        await rig.copy("third")
        rig.watcher.undoClear()
        #expect(rig.texts == ["kept", "third", "second", "first"])
        #expect(!rig.watcher.canUndoClear)
    }

    @Test func whatWasClearedIsGoneOnceTheTabCloses() async {
        let rig = rig()
        await rig.copy("first")
        rig.watcher.clearHistory()
        rig.watcher.forgetCleared()
        rig.watcher.undoClear()
        #expect(rig.watcher.history.entries.isEmpty)
    }

    @Test func aRefusedReadIsSaid() async {
        let rig = rig()
        rig.clipboard.denied = true
        rig.clipboard.originalRefused = true
        await rig.copy("first")
        #expect(rig.refused)
        #expect(rig.watcher.history.entries.isEmpty)
    }

    /// Both sides on a real, private pasteboard.
    @Test func keepsAndCopiesAgainOnARealPasteboard() async throws {
        let name = NSPasteboard.Name("notch.tests.\(UUID().uuidString)")
        let pasteboard = NSPasteboard(name: name)
        defer { pasteboard.releaseGlobally() }
        let watcher = ClipboardWatcher(
            open: { SystemClipboard(name: name) }, now: { Date(timeIntervalSinceReferenceDate: 0) },
            every: { _ in {} }, cleaned: { _ in }, refused: { _ in })
        watcher.setKeepsHistory(true)
        watcher.setCleansLinks(true)
        func copy(_ text: String) async {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            await watcher.look()
        }
        await copy("a note")
        await copy(tracked)
        #expect(watcher.history.entries.map(\.preview) == [cleaned, "a note"])
        #expect(pasteboard.string(forType: .string) == cleaned)
        #expect(watcher.copy(try #require(watcher.history.entries.last).id))
        #expect(pasteboard.string(forType: .string) == "a note")
        await watcher.look()
        #expect(watcher.history.entries.map(\.preview) == ["a note", cleaned])
    }
}
