import Foundation
import Testing

@testable import NotchCore

/// The app's own Arabic tables, read from the repository.
struct ArabicTableTests {
    private static let resources = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Resources")

    private func text(_ key: String, table: String, region: String, _ count: Int) throws -> String {
        let bundle = try #require(Bundle(url: Self.resources))
        let locale = Localization.locale(base: Locale(identifier: "en_\(region)"), language: "ar")
        return Localization.string(
            key, table: table, language: "ar", in: bundle, locale: locale,
            arguments: [count], marksMissingKeys: true)
    }

    @Test(arguments: [
        ("week.events", "Calendar", ["لا توجد مواعيد", "موعد واحد", "موعدان", "٣ مواعيد", "١٠ مواعيد", "١١ موعدًا", "٩٩ موعدًا", "١٠٠ موعد"]),
        ("duration.minutes", "Calendar", ["٠ دقيقة", "دقيقة", "دقيقتين", "٣ دقائق", "١٠ دقائق", "١١ دقيقة", "٩٩ دقيقة", "١٠٠ دقيقة"]),
        ("duration.hours", "Calendar", ["٠ ساعة", "ساعة", "ساعتين", "٣ ساعات", "١٠ ساعات", "١١ ساعة", "٩٩ ساعة", "١٠٠ ساعة"]),
        ("alert.files", "Tray", ["لا ملفات", "ملف واحد", "ملفان", "٣ ملفات", "١٠ ملفات", "١١ ملفًا", "٩٩ ملفًا", "١٠٠ ملف"]),
    ])
    func countsAgree(key: String, table: String, expected: [String]) throws {
        let counts = [0, 1, 2, 3, 10, 11, 99, 100]
        #expect(try counts.map { try text(key, table: table, region: "EG", $0) } == expected)
    }

    @Test(arguments: [("EG", "امتلأ الدرج (الحد ٥٠)"), ("AE", "امتلأ الدرج (الحد 50)")])
    func digitsFollowTheRegion(region: String, expected: String) throws {
        #expect(try text("notice.full", table: "Tray", region: region, 50) == expected)
    }

    @Test(arguments: [("ar", "الآن، حتى ٥"), ("en", "الآن, حتى ٥")])
    func joinsSpokenPartsWithTheLanguagesComma(language: String, expected: String) {
        #expect(Localization.joined(["الآن", "حتى ٥"], language: language) == expected)
    }
}
