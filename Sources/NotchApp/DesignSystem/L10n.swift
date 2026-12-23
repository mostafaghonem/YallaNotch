import NotchCore
import SwiftUI

/// The app's strings in the language the settings choose. Reading it in a view body follows the
/// setting, so a language change shows at once.
@Observable
final class L10n {
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let bundle: Bundle
    @ObservationIgnored private let baseLocale: Locale?

    /// `baseLocale` supplies the region and clock preferences; nil follows the user's.
    init(settings: AppSettings, bundle: Bundle = .main, baseLocale: Locale? = nil) {
        self.settings = settings
        self.bundle = bundle
        self.baseLocale = baseLocale
    }

    var locale: Locale {
        Localization.locale(base: baseLocale ?? .current, language: language)
    }

    var layoutDirection: LayoutDirection {
        Locale.Language(identifier: language).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    func callAsFunction(_ key: String, table: String, _ args: CVarArg...) -> String {
        #if DEBUG
        let marksMissingKeys = true
        #else
        let marksMissingKeys = false
        #endif
        return Localization.string(
            key, table: table, language: language, in: bundle, locale: locale,
            arguments: args, marksMissingKeys: marksMissingKeys)
    }

    func joined(_ parts: [String]) -> String {
        Localization.joined(parts, language: language)
    }

    private var language: String {
        Localization.language(for: settings.language, preferred: bundle.preferredLocalizations)
    }
}
