import Testing
@testable import NotchCore

struct TextDirectionTests {
    @Test(arguments: ["Report", "  12:00 call", "(Draft) notes", "Call أحمد", "\u{200E}مرحبا", "éclair", "Fix the parser", "fix القارئ"])
    func startsLeftToRight(text: String) {
        #expect(TextDirection.of(text) == .leftToRight)
    }

    @Test(arguments: ["تقرير", "  12:00 مكالمة", "«مسودة»", "اجتماع Design", "\u{200F}Report", "\u{061C}12", "שלום",
        "إصلاح القارئ", "إصلاح parser", "  12:30 — مراجعة", "🙂 مرحبا"])
    func startsRightToLeft(text: String) {
        #expect(TextDirection.of(text) == .rightToLeft)
    }

    /// Digits, Arabic ones too, and marks have no direction of their own.
    @Test(arguments: ["", "   ", "12:30", "١٢:٣٠", "... !", "🎉"])
    func hasNoDirection(text: String) {
        #expect(TextDirection.of(text) == nil)
    }
}
