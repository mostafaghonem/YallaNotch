import Foundation

/// The rules behind the app's strings. They live in `.lproj` folders of one bundle, and the
/// language can change while the app runs, so `Bundle`'s own language choice is not used.
public enum Localization {
    public static func language(for choice: LanguageChoice, preferred: [String]) -> String {
        switch choice {
        case .english: "en"
        case .arabic: "ar"
        case .system: preferred.first ?? "en"
        }
    }

    /// `base` with another language, keeping its region, calendar and clock preferences.
    public static func locale(base: Locale, language: String) -> Locale {
        var components = Locale.Components(locale: base)
        components.languageComponents = Locale.Language.Components(identifier: language)
        components.languageComponents.region = base.region
        components.region = base.region
        return Locale(components: components)
    }

    /// Short facts in one line, as VoiceOver reads them, with the language's comma.
    public static func joined(_ parts: [String], language: String) -> String {
        parts.joined(separator: language == "ar" ? "، " : ", ")
    }

    /// Looks `key` up in `table` of the bundle's `language`, plural rules included.
    public static func string(
        _ key: String, table: String, language: String, in bundle: Bundle, locale: Locale,
        arguments: [CVarArg], marksMissingKeys: Bool
    ) -> String {
        let localized = bundle.url(forResource: language, withExtension: "lproj").flatMap(Bundle.init(url:))
        let missing = "\u{0}"
        let format = (localized ?? bundle).localizedString(forKey: key, value: missing, table: table)
        guard format != missing else { return marksMissingKeys ? "⟨\(key)⟩" : key }
        guard !arguments.isEmpty else { return format }
        return String(format: format, locale: locale, arguments: arguments)
    }
}
