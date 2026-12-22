import Foundation
import Testing

@testable import NotchCore

/// Writes a bundle with one `.lproj` per language into a temporary folder.
private func makeBundle(strings: [String: String] = [:], plurals: [String: Any] = [:]) throws -> Bundle {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("l10n-\(UUID().uuidString).bundle")
    for language in ["en", "ar"] {
        let folder = root.appendingPathComponent("\(language).lproj")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let text = strings[language] {
            try text.write(to: folder.appendingPathComponent("Test.strings"), atomically: true, encoding: .utf8)
        }
        if let plural = plurals[language] {
            let data = try PropertyListSerialization.data(fromPropertyList: plural, format: .xml, options: 0)
            try data.write(to: folder.appendingPathComponent("Test.stringsdict"))
        }
    }
    return try #require(Bundle(url: root))
}

struct LocalizationTests {
    @Test func choosesTheLanguage() {
        #expect(Localization.language(for: .english, preferred: ["ar"]) == "en")
        #expect(Localization.language(for: .arabic, preferred: ["en"]) == "ar")
        #expect(Localization.language(for: .system, preferred: ["ar"]) == "ar")
        #expect(Localization.language(for: .system, preferred: []) == "en")
    }

    @Test func localeKeepsTheRegionAndTakesTheLanguage() {
        let locale = Localization.locale(base: Locale(identifier: "en_EG"), language: "ar")
        #expect(locale.language.languageCode?.identifier == "ar")
        #expect(locale.region?.identifier == "EG")
    }

    @Test func localeKeepsTheClockPreference() {
        let locale = Localization.locale(base: Locale(identifier: "en_US@hours=h23"), language: "ar")
        #expect(locale.hourCycle == .zeroToTwentyThree)
    }

    @Test func readsTheChosenLanguage() throws {
        let bundle = try makeBundle(strings: ["en": "\"hello\" = \"Hello\";", "ar": "\"hello\" = \"مرحبا\";"])
        let arabic = Localization.string(
            "hello", table: "Test", language: "ar", in: bundle, locale: Locale(identifier: "ar"),
            arguments: [], marksMissingKeys: true)
        #expect(arabic == "مرحبا")
    }

    @Test(arguments: [(true, "⟨absent⟩"), (false, "absent")])
    func showsAMissingKey(marks: Bool, expected: String) throws {
        let bundle = try makeBundle(strings: ["en": "\"hello\" = \"Hello\";"])
        let text = Localization.string(
            "absent", table: "Test", language: "en", in: bundle, locale: Locale(identifier: "en"),
            arguments: [], marksMissingKeys: marks)
        #expect(text == expected)
    }

    @Test func formatsArguments() throws {
        let bundle = try makeBundle(strings: ["en": "\"left\" = \"%@ left, 100%% sure\";"])
        let text = Localization.string(
            "left", table: "Test", language: "en", in: bundle, locale: Locale(identifier: "en"),
            arguments: ["5 min"], marksMissingKeys: true)
        #expect(text == "5 min left, 100% sure")
    }

    @Test func leavesPercentSignsAloneWithoutArguments() throws {
        let bundle = try makeBundle(strings: ["en": "\"full\" = \"100% full\";"])
        let text = Localization.string(
            "full", table: "Test", language: "en", in: bundle, locale: Locale(identifier: "en"),
            arguments: [], marksMissingKeys: true)
        #expect(text == "100% full")
    }

    /// Arabic has six plural forms, so it shows that the `.stringsdict` rules really apply.
    @Test(arguments: [(0, "zero"), (1, "one"), (2, "two"), (3, "few 3"), (11, "many 11"), (100, "other 100")])
    func picksThePluralForm(count: Int, expected: String) throws {
        let entry: [String: Any] = [
            "files": [
                "NSStringLocalizedFormatKey": "%#@n@",
                "n": [
                    "NSStringFormatSpecTypeKey": "NSStringPluralRuleType",
                    "NSStringFormatValueTypeKey": "d",
                    "zero": "zero", "one": "one", "two": "two",
                    "few": "few %d", "many": "many %d", "other": "other %d",
                ],
            ]
        ]
        let bundle = try makeBundle(plurals: ["ar": entry])
        let text = Localization.string(
            "files", table: "Test", language: "ar", in: bundle, locale: Locale(identifier: "ar@numbers=latn"),
            arguments: [count], marksMissingKeys: true)
        #expect(text == expected)
    }
}
