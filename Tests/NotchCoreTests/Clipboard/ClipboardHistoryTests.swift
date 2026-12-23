import Foundation
import Testing
@testable import NotchCore

/// The rules of the history: copies in order, the same copy again, links, pins, limits, search.
struct ClipboardHistoryTests {
    private let megabyte = 1024 * 1024

    private func date(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private func text(_ string: String, at seconds: Double) -> ClipboardEntry {
        ClipboardEntry(content: ClipboardItem(entries: [
            .init(type: "public.utf8-plain-text", data: Data(string.utf8))
        ]), copiedAt: date(seconds))!
    }

    /// A picture of `size` bytes. Different `tag` values make different pictures.
    private func picture(_ size: Int, tag: UInt8, at seconds: Double) -> ClipboardEntry {
        ClipboardEntry(content: ClipboardItem(entries: [
            .init(type: "public.png", data: Data(repeating: tag, count: size))
        ]), copiedAt: date(seconds))!
    }

    private func texts(_ history: ClipboardHistory) -> [String] {
        history.entries.compactMap(\.preview)
    }

    @Test func theConstantsAreTheLimitsOfTheBrief() {
        #expect(ClipboardHistory.most == 50)
        #expect(ClipboardHistory.mostPinned == 5)
        #expect(ClipboardHistory.mostBytes == 50 * 1024 * 1024)
    }

    @Test func whatWasClearedComesBackByItsDateWithinTheLimits() {
        var history = ClipboardHistory()
        let old = (1...ClipboardHistory.most).map { text("old \($0)", at: Double($0)) }
        history.add(text("new", at: 100))
        history.add(text("old 50", at: 101))
        history.restore(old)
        #expect(history.entries.count == ClipboardHistory.most)
        // The same content is not brought back twice, and the oldest gives way.
        #expect(Array(texts(history).prefix(3)) == ["old 50", "new", "old 49"])
        #expect(texts(history).filter { $0 == "old 50" }.count == 1)
        #expect(texts(history).last == "old 2")
    }

    @Test func newestFirst() {
        var history = ClipboardHistory()
        history.add(text("a", at: 1))
        history.add(text("b", at: 2))
        #expect(texts(history) == ["b", "a"])
    }

    @Test func aCopyTheSameAsAnotherMovesItToTheFront() {
        var history = ClipboardHistory()
        history.add(text("x", at: 1))
        history.add(text("y", at: 2))
        let again = text("x", at: 3)
        history.add(again)
        #expect(history.entries.map(\.id) == [again.id, history.entries[1].id])
        #expect(texts(history) == ["x", "y"])
    }

    @Test func threeCopiesInARowLeaveOneEntry() {
        var history = ClipboardHistory()
        history.add(text("same", at: 1))
        history.add(text("same", at: 2))
        history.add(text("same", at: 3))
        #expect(history.entries.count == 1)
        #expect(history.entries.first?.copiedAt == date(3))
    }

    @Test func aPinnedCopyTheSameIsReplacedInItsPlace() {
        var history = ClipboardHistory()
        let first = text("x", at: 1)
        let second = text("a", at: 2)
        history.add(first)
        history.add(second)
        history.setPinned(first.id, true)
        history.setPinned(second.id, true)
        let again = text("x", at: 3)
        history.add(again)
        #expect(history.entries.map(\.id) == [again.id, second.id])
        #expect(history.entries.first?.isPinned == true)
        #expect(history.entries.first?.copiedAt == date(3))
        #expect(history.entries.count == 2)
    }

    @Test func thePinnedFlagComesFromTheReplacedCopyNotTheNewOne() {
        var history = ClipboardHistory()
        let pinned = text("x", at: 1)
        history.add(pinned)
        history.setPinned(pinned.id, true)
        history.add(text("x", at: 2))
        #expect(history.entries.first?.isPinned == true)
        #expect(history.entries.count == 1)
    }

    @Test func aPinnedCopyKeepsItsPlaceAmongTheOthers() {
        var history = ClipboardHistory()
        let older = text("older", at: 1)
        let pinnedOne = text("first", at: 2)
        let pinnedTwo = text("second", at: 3)
        history.add(older)
        history.add(pinnedOne)
        history.add(pinnedTwo)
        history.setPinned(pinnedOne.id, true)
        history.setPinned(pinnedTwo.id, true)
        history.add(text("first", at: 4))
        #expect(texts(history) == ["first", "second", "older"])
    }

    @Test func unpinningPutsTheEntryBackByItsDate() {
        var history = ClipboardHistory()
        let old = text("a", at: 1)
        history.add(old)
        history.add(text("c", at: 3))
        history.add(text("b", at: 5))
        history.setPinned(old.id, true)
        #expect(texts(history) == ["a", "b", "c"])
        history.setPinned(old.id, false)
        #expect(texts(history) == ["b", "c", "a"])
    }

    @Test func pinnedEntriesComeFirstInThePinOrder() {
        var history = ClipboardHistory()
        let a = text("a", at: 1)
        let b = text("b", at: 2)
        let c = text("c", at: 3)
        history.add(a)
        history.add(b)
        history.add(c)
        history.setPinned(b.id, true)
        history.setPinned(a.id, true)
        #expect(texts(history) == ["b", "a", "c"])
    }

    @Test func fiveCanBePinnedAndNoMore() {
        var history = ClipboardHistory()
        let items = (0..<6).map { text("\($0)", at: Double($0)) }
        items.forEach { history.add($0) }
        for item in items.prefix(5) {
            let ok1 = history.setPinned(item.id, true)
            #expect(ok1)
        }
        let ok2 = history.setPinned(items[5].id, true)
        #expect(!ok2)
        #expect(history.entries.filter(\.isPinned).count == 5)
    }

    @Test func pinningAPinnedEntryAgainChangesNothing() {
        var history = ClipboardHistory()
        let items = (0..<5).map { text("\($0)", at: Double($0)) }
        items.forEach { history.add($0) }
        for item in items {
            history.setPinned(item.id, true)
        }
        let before = history
        let ok3 = history.setPinned(items[2].id, true)
        #expect(ok3)
        #expect(history == before)
    }

    @Test func anUnknownIdCannotBePinnedOrUnpinned() {
        var history = ClipboardHistory()
        let ok4 = history.setPinned(UUID(), true)
        #expect(!ok4)
        let ok5 = history.setPinned(UUID(), false)
        #expect(!ok5)
    }

    @Test func unpinningAnUnpinnedEntryIsNoChange() {
        var history = ClipboardHistory()
        let one = text("a", at: 1)
        history.add(one)
        let ok6 = history.setPinned(one.id, false)
        #expect(ok6)
        #expect(texts(history) == ["a"])
    }

    @Test func removeTakesOutOnePinnedOrNot() {
        var history = ClipboardHistory()
        let a = text("a", at: 1)
        let b = text("b", at: 2)
        history.add(a)
        history.add(b)
        history.setPinned(a.id, true)
        history.remove(a.id)
        history.remove(b.id)
        #expect(history.entries.isEmpty)
    }

    @Test func clearKeepsThePinned() {
        var history = ClipboardHistory()
        let a = text("a", at: 1)
        history.add(a)
        history.add(text("b", at: 2))
        history.setPinned(a.id, true)
        history.clear()
        #expect(texts(history) == ["a"])
    }

    @Test func fiftyEntriesFitAndTheFiftyFirstPushesOutTheOldest() {
        var history = ClipboardHistory()
        for index in 0..<50 {
            let ok7 = history.add(text("\(index)", at: Double(index)))
            #expect(ok7)
        }
        #expect(history.entries.count == 50)
        history.add(text("50", at: 50))
        #expect(history.entries.count == 50)
        #expect(texts(history).last == "1")
        #expect(texts(history).first == "50")
    }

    @Test func thePinnedOnesAreNotTakenForTheCount() {
        var history = ClipboardHistory()
        let oldest = text("keep", at: 0)
        history.add(oldest)
        history.setPinned(oldest.id, true)
        for index in 1...50 {
            history.add(text("\(index)", at: Double(index)))
        }
        #expect(history.entries.count == 50)
        #expect(texts(history).first == "keep")
        #expect(!texts(history).contains("1"))
    }

    @Test func fiftyMegabytesFitAndMoreTakesTheOldestOut() {
        var history = ClipboardHistory()
        for index in 0..<5 {
            let ok8 = history.add(picture(10 * megabyte, tag: UInt8(index), at: Double(index)))
            #expect(ok8)
        }
        #expect(history.entries.count == 5)
        history.add(picture(1, tag: 9, at: 9))
        #expect(history.entries.count == 5)
        #expect(!history.entries.contains { $0.size == 10 * megabyte && $0.copiedAt == date(0) })
        #expect(history.entries.map(\.size).reduce(0, +) == 40 * megabyte + 1)
    }

    @Test func anEntryOfExactlyTenMegabytesIsAccepted() {
        var history = ClipboardHistory()
        let ok9 = history.add(picture(CopyFilter.longestEntry, tag: 1, at: 1))
        #expect(ok9)
        #expect(history.entries.count == 1)
    }

    @Test func anEntryOverTenMegabytesIsRefusedAndNothingChanges() {
        var history = ClipboardHistory()
        history.add(text("a", at: 1))
        let before = history
        let ok10 = history.add(picture(CopyFilter.longestEntry + 1, tag: 1, at: 2))
        #expect(!ok10)
        #expect(history == before)
    }

    @Test func pinnedOnesFillTheMemoryAndANewOneIsRefused() {
        var history = ClipboardHistory()
        for index in 0..<5 {
            let item = picture(10 * megabyte, tag: UInt8(index), at: Double(index))
            history.add(item)
            history.setPinned(item.id, true)
        }
        let before = history
        let ok11 = history.add(picture(10 * megabyte, tag: 9, at: 9))
        #expect(!ok11)
        #expect(history == before)
    }

    @Test func aPinnedPictureCopiedAgainFitsBecauseItsOldCopyLeaves() {
        var history = ClipboardHistory()
        for index in 0..<5 {
            let item = picture(10 * megabyte, tag: UInt8(index), at: Double(index))
            history.add(item)
            history.setPinned(item.id, true)
        }
        let again = picture(10 * megabyte, tag: 2, at: 9)
        let ok12 = history.add(again)
        #expect(ok12)
        #expect(history.entries.count == 5)
        #expect(history.entries[2].id == again.id)
        #expect(history.entries[2].isPinned)
    }

    @Test func aLinkAndItsCleanedFormReplaceEachOtherForwards() {
        var history = ClipboardHistory()
        history.add(text("https://e.com/a?utm_source=x&id=7", at: 1))
        history.add(text("https://e.com/a?id=7", at: 2))
        #expect(texts(history) == ["https://e.com/a?id=7"])
    }

    @Test func aCleanedLinkAndItsOriginalReplaceEachOtherBackwards() {
        var history = ClipboardHistory()
        history.add(text("https://e.com/a?id=7", at: 1))
        history.add(text("https://e.com/a?utm_source=x&id=7", at: 2))
        #expect(texts(history) == ["https://e.com/a?utm_source=x&id=7"])
    }

    @Test func onlyTheNewestUnpinnedIsCheckedForACleanedLink() {
        var history = ClipboardHistory()
        history.add(text("https://e.com/a?utm_source=x&id=7", at: 1))
        history.add(text("other", at: 2))
        history.add(text("https://e.com/a?id=7", at: 3))
        #expect(texts(history).count == 3)
    }

    @Test func aCleanedCopyTakesThePinnedPlaceAndTheTrackedNewestGoes() {
        var history = ClipboardHistory()
        let cleaned = text("https://e.com/a?id=7", at: 1)
        history.add(cleaned)
        history.setPinned(cleaned.id, true)
        history.add(text("https://e.com/a?utm_source=x&id=7", at: 2))
        history.add(text("https://e.com/a?id=7", at: 3))
        #expect(texts(history) == ["https://e.com/a?id=7"])
        #expect(history.entries.first?.isPinned == true)
        #expect(history.entries.first?.copiedAt == date(3))
    }

    @Test func noteUsedMakesAnEntryTheNewestUnpinned() {
        var history = ClipboardHistory()
        let a = text("a", at: 1)
        history.add(a)
        history.add(text("b", at: 2))
        history.noteUsed(a.id, at: date(3))
        #expect(texts(history) == ["a", "b"])
        #expect(history.entries.first?.copiedAt == date(3))
    }

    @Test func noteUsedOnAPinnedEntryKeepsItsPlace() {
        var history = ClipboardHistory()
        let a = text("a", at: 1)
        let b = text("b", at: 2)
        history.add(a)
        history.add(b)
        history.setPinned(a.id, true)
        history.setPinned(b.id, true)
        history.noteUsed(b.id, at: date(5))
        #expect(texts(history) == ["a", "b"])
        #expect(history.entries.last?.copiedAt == date(5))
    }

    @Test func aPictureIsMatchedByNoSearch() {
        var history = ClipboardHistory()
        history.add(picture(4, tag: 1, at: 1))
        #expect(history.matching("png", locale: Locale(identifier: "en_US")).isEmpty)
        #expect(history.matching("", locale: Locale(identifier: "en_US")).count == 1)
    }

    @Test func everyWordMustBeThereInAnyOrderWithoutCase() {
        var history = ClipboardHistory()
        history.add(text("Hello big World", at: 1))
        history.add(text("Hello only", at: 2))
        let found = history.matching("world HELLO", locale: Locale(identifier: "en_US"))
        #expect(found.compactMap(\.preview) == ["Hello big World"])
    }

    @Test func accentsDoNotCount() {
        var history = ClipboardHistory()
        history.add(text("Café au lait", at: 1))
        #expect(history.matching("cafe", locale: Locale(identifier: "en_US")).count == 1)
    }

    @Test func emptySearchGivesEverything() {
        var history = ClipboardHistory()
        history.add(text("a", at: 1))
        history.add(text("b", at: 2))
        #expect(history.matching("  ", locale: Locale(identifier: "en_US")).count == 2)
    }

    /// What is not a search gives everything, and is counted as everything.
    @Test(arguments: [("", false), ("  ", false), ("\u{0640}", false), ("zebra", true), (" a ", true)])
    func onlyASearchWithSomethingToLookForIsOne(search: String, isSearch: Bool) {
        #expect(ClipboardHistory.isSearch(search, locale: Locale(identifier: "ar")) == isSearch)
    }

    @Test func arabicMatchesWithAndWithoutMarks() {
        var history = ClipboardHistory()
        history.add(text("مرحبا بالعالم", at: 1))
        history.add(text("مَرْحَبًا", at: 2))
        let ar = Locale(identifier: "ar")
        #expect(history.matching("مرحبا", locale: ar).count == 2)
        #expect(history.matching("مَرْحَبًا", locale: ar).count == 2)
        #expect(history.matching("بالعالم مرحبا", locale: ar).count == 1)
    }

    @Test func tatweelIsIgnored() {
        var history = ClipboardHistory()
        history.add(text("مـرحبـا", at: 1))
        #expect(history.matching("مرحبا", locale: Locale(identifier: "ar")).count == 1)
    }

    @Test func alefFormsMatchEachOther() {
        var history = ClipboardHistory()
        history.add(text("أحمد إبراهيم آمال ٱلله", at: 1))
        let ar = Locale(identifier: "ar")
        #expect(history.matching("احمد", locale: ar).count == 1)
        #expect(history.matching("ابراهيم", locale: ar).count == 1)
        #expect(history.matching("امال", locale: ar).count == 1)
        #expect(history.matching("الله", locale: ar).count == 1)
    }

    @Test func yaAndTaMarbutaMatchTheirPairs() {
        var history = ClipboardHistory()
        history.add(text("على مدرسة", at: 1))
        let ar = Locale(identifier: "ar")
        #expect(history.matching("علي", locale: ar).count == 1)
        #expect(history.matching("مدرسه", locale: ar).count == 1)
    }

    @Test func arabicAndLatinMixedInOneSearch() {
        var history = ClipboardHistory()
        history.add(text("Swift لغة البرمجة", at: 1))
        history.add(text("Swift only", at: 2))
        let found = history.matching("swift البرمجه", locale: Locale(identifier: "ar"))
        #expect(found.compactMap(\.preview) == ["Swift لغة البرمجة"])
    }

    @Test func aSearchOfOnlyMarksMatchesEverything() {
        var history = ClipboardHistory()
        history.add(text("a", at: 1))
        #expect(history.matching("َّ", locale: Locale(identifier: "ar")).count == 1)
    }
}
