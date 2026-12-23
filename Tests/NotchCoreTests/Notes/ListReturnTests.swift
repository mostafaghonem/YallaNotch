import Foundation
import Testing
@testable import NotchCore

struct ListReturnTests {
    /// The text and caret after Return, with "|" for the caret. Nil for an ordinary Return.
    private func pressed(_ marked: String) -> String? {
        let parts = marked.components(separatedBy: "|")
        let text = parts.joined()
        let start = parts[0].utf16.count
        let length = parts.count == 3 ? parts[1].utf16.count : 0
        guard let edit = ListReturn.edit(in: text, selection: NSRange(location: start, length: length))
        else { return nil }
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.text) as NSString
        let caret = edit.range.location + edit.text.utf16.count
        return result.substring(to: caret) + "|" + result.substring(from: caret)
    }

    @Test(arguments: ["- ", "• "]) func theNextLineStartsTheSameWay(marker: String) {
        #expect(pressed("\(marker)milk|") == "\(marker)milk\n\(marker)|")
    }

    @Test func arabicAndEmojiBeforeTheCaret() {
        #expect(pressed("- حليب|") == "- حليب\n- |")
        #expect(pressed("😀\n• a 👨‍👩‍👧|") == "😀\n• a 👨‍👩‍👧\n• |")
    }

    @Test func insideAnItemSplitsIt() {
        #expect(pressed("- ab|cd\nx") == "- ab\n- |cd\nx")
    }

    @Test func anEmptyItemEndsTheList() {
        #expect(pressed("- a\n- |") == "- a\n|")
        #expect(pressed("- a\n• |\nafter") == "- a\n|\nafter")
        #expect(pressed("-   |") == "|")
    }

    @Test func aWindowsLineEndStaysAsItWas() {
        #expect(pressed("- a|\r\nb") == "- a\n- |\r\nb")
        #expect(pressed("- |\r\nb") == "|\r\nb")
    }

    @Test func aSelectionIsReplaced() {
        #expect(pressed("- a|bc|d") == "- a\n- |d")
    }

    @Test(arguments: ["|", "milk|", "-milk|", " - milk|", "1. a|", "|- a", "-| a", "- a\n|"])
    func anOrdinaryReturn(marked: String) {
        #expect(pressed(marked) == nil)
    }

    @Test func aSelectionOutsideTheTextIsLeftAlone() {
        #expect(ListReturn.edit(in: "- a", selection: NSRange(location: 2, length: 5)) == nil)
    }
}
