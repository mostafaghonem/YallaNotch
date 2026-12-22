import Foundation
import Observation

public enum ThemeID: String, CaseIterable, Codable, Sendable {
    case black, white, glass
}

public enum LanguageChoice: String, CaseIterable, Codable, Sendable {
    case system, english, arabic
}

/// The user's choices, saved to `UserDefaults` as they change.
@MainActor @Observable
public final class AppSettings {
    private enum Key {
        static let theme = "settings.theme"
        static let language = "settings.language"
        static let opensOnHover = "settings.opensOnHover"
        static let showsOnAllDisplays = "settings.showsOnAllDisplays"
        static let disabledPills = "settings.disabledPills"
        static let disabledAlerts = "settings.disabledAlerts"
    }

    @ObservationIgnored private let defaults: UserDefaults

    public var theme: ThemeID {
        didSet { defaults.set(theme.rawValue, forKey: Key.theme) }
    }
    public var language: LanguageChoice {
        didSet { defaults.set(language.rawValue, forKey: Key.language) }
    }
    public var opensOnHover: Bool {
        didSet { defaults.set(opensOnHover, forKey: Key.opensOnHover) }
    }
    public var showsOnAllDisplays: Bool {
        didSet { defaults.set(showsOnAllDisplays, forKey: Key.showsOnAllDisplays) }
    }
    public var disabledPills: Set<PillKind> {
        didSet { defaults.set(disabledPills.map(\.rawValue).sorted(), forKey: Key.disabledPills) }
    }
    public var disabledAlerts: Set<AlertKind> {
        didSet { defaults.set(disabledAlerts.map(\.rawValue).sorted(), forKey: Key.disabledAlerts) }
    }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        theme = defaults.string(forKey: Key.theme).flatMap(ThemeID.init) ?? .black
        language = defaults.string(forKey: Key.language).flatMap(LanguageChoice.init) ?? .system
        // Not `bool(forKey:)`, which turns a missing or corrupt value into false.
        opensOnHover = defaults.object(forKey: Key.opensOnHover) as? Bool ?? true
        showsOnAllDisplays = defaults.object(forKey: Key.showsOnAllDisplays) as? Bool ?? true
        disabledPills = Set((defaults.stringArray(forKey: Key.disabledPills) ?? []).compactMap(PillKind.init))
        disabledAlerts = Set((defaults.stringArray(forKey: Key.disabledAlerts) ?? []).compactMap(AlertKind.init))
    }
}

/// The switches of the settings window, which store what is off.
extension AppSettings {
    public func isOn(_ kind: PillKind) -> Bool { !disabledPills.contains(kind) }
    public func isOn(_ kind: AlertKind) -> Bool { !disabledAlerts.contains(kind) }

    public func set(_ kind: PillKind, on: Bool) {
        if on { disabledPills.remove(kind) } else { disabledPills.insert(kind) }
    }

    public func set(_ kind: AlertKind, on: Bool) {
        if on { disabledAlerts.remove(kind) } else { disabledAlerts.insert(kind) }
    }
}
