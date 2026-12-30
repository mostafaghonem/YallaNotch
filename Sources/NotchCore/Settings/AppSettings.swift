import CoreFoundation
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
        static let mcpEnabled = "settings.mcpEnabled"
        static let theme = "settings.theme"
        static let language = "settings.language"
        static let opensOnHover = "settings.opensOnHover"
        static let showsOnAllDisplays = "settings.showsOnAllDisplays"
        static let disabledPills = "settings.disabledPills"
        static let disabledAlerts = "settings.disabledAlerts"
        static let hiddenTabs = "settings.hiddenTabs"
        static let linkCleaned = "settings.linkCleaned"
        static let keepsClipboard = "settings.keepsClipboard"
        static let prayerCity = "settings.prayer.city"
        static let prayerMethod = "settings.prayer.method"
        static let asrRule = "settings.prayer.asr"
        static let prayerPill = "settings.prayer.pill"
        static let prayerSound = "settings.prayer.sound"
        static let prayerSoundFile = "settings.prayer.soundFile"
        static let prayerSoundName = "settings.prayer.soundName"
        static let radioVolume = "settings.radio.volume"
    }

    @ObservationIgnored private let defaults: UserDefaults

    public internal(set) var mcpEnabled: Bool {
        didSet { defaults.set(mcpEnabled, forKey: Key.mcpEnabled) }
    }

    private static func consent(in defaults: UserDefaults) -> Bool {
        // The app must ignore launch arguments, registered defaults and global preferences.
        let value: Any?
        if defaults === UserDefaults.standard {
            guard let id = Bundle.main.bundleIdentifier else { return false }
            value = defaults.persistentDomain(forName: id)?[Key.mcpEnabled]
        } else {
            // Injected suites have no public domain name.
            guard defaults.volatileDomain(forName: UserDefaults.argumentDomain)[Key.mcpEnabled] == nil,
                  defaults.volatileDomain(forName: UserDefaults.registrationDomain)[Key.mcpEnabled] == nil
            else { return false }
            value = defaults.object(forKey: Key.mcpEnabled)
        }
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
            return false
        }
        return number.boolValue
    }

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
    /// What is off. `linkCleaned` is in it until it is turned on with `set(_:on:)`, which alone
    /// changes it.
    public var disabledAlerts: Set<AlertKind> {
        get { cleansLinks ? storedDisabledAlerts : storedDisabledAlerts.union([.linkCleaned]) }
        set { storedDisabledAlerts = newValue.subtracting([.linkCleaned]) }
    }
    private var storedDisabledAlerts: Set<AlertKind> {
        didSet { defaults.set(storedDisabledAlerts.map(\.rawValue).sorted(), forKey: Key.disabledAlerts) }
    }
    /// Its own yes or no: it is off at first, which a list of what is off cannot say for a list
    /// stored before link cleaning existed.
    private var cleansLinks: Bool {
        didSet { defaults.set(cleansLinks, forKey: Key.linkCleaned) }
    }
    /// The clipboard history is on. The history itself is never stored.
    public var keepsClipboard: Bool {
        didSet { defaults.set(keepsClipboard, forKey: Key.keepsClipboard) }
    }
    /// Whether the history is to be kept now. A hidden tab keeps nothing: copies must not be
    /// gathered where they cannot be seen.
    public var keepsClipboardHistory: Bool { keepsClipboard && isShown(.clipboard) }
    /// macOS refuses the app the clipboard. Said by the running watcher for the settings window
    /// and the clipboard tab, and not stored.
    public var clipboardAccessRefused = false

    /// Never Home.
    public var hiddenTabs: Set<ModuleID> {
        didSet {
            // Sets itself once more, without Home, and saves then.
            guard !hiddenTabs.contains(.home) else {
                hiddenTabs.remove(.home)
                return
            }
            defaults.set(hiddenTabs.map(\.rawValue).sorted(), forKey: Key.hiddenTabs)
        }
    }

    public var prayerCity: PrayerCity {
        didSet { defaults.set(prayerCity.id, forKey: Key.prayerCity) }
    }
    public var prayerMethod: PrayerMethod {
        didSet { defaults.set(prayerMethod.rawValue, forKey: Key.prayerMethod) }
    }
    public var asrRule: AsrRule {
        didSet { defaults.set(asrRule.rawValue, forKey: Key.asrRule) }
    }
    public var prayerPill: PrayerPillSetting {
        didSet { defaults.set(prayerPill.rawValue, forKey: Key.prayerPill) }
    }
    public var prayerSound: PrayerSound {
        didSet {
            var bookmark: Data?
            var name: String?
            let choice: String
            switch prayerSound {
            case .standard: choice = "default"
            case .silent: choice = "none"
            case .file(let data, let fileName):
                (choice, bookmark, name) = ("file", data, fileName)
            }
            defaults.set(choice, forKey: Key.prayerSound)
            // Setting nil removes what was there.
            defaults.set(bookmark, forKey: Key.prayerSoundFile)
            defaults.set(name, forKey: Key.prayerSoundName)
        }
    }

    /// Of the Quran radio alone, from 0 to 1.
    public var radioVolume: Double {
        didSet {
            // Sets itself once more, within bounds, and saves then.
            let bounded = min(max(radioVolume, 0), 1)
            guard bounded == radioVolume else {
                radioVolume = bounded
                return
            }
            // As an object, so that a stand-in store which keeps nothing need override only that.
            defaults.set(NSNumber(value: radioVolume), forKey: Key.radioVolume)
        }
    }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        mcpEnabled = Self.consent(in: defaults)
        theme = defaults.string(forKey: Key.theme).flatMap(ThemeID.init) ?? .black
        language = defaults.string(forKey: Key.language).flatMap(LanguageChoice.init) ?? .system
        // Not `bool(forKey:)`, which turns a missing or corrupt value into false.
        opensOnHover = defaults.object(forKey: Key.opensOnHover) as? Bool ?? true
        showsOnAllDisplays = defaults.object(forKey: Key.showsOnAllDisplays) as? Bool ?? true
        disabledPills = Set((defaults.stringArray(forKey: Key.disabledPills) ?? []).compactMap(PillKind.init))
        storedDisabledAlerts = Set((defaults.stringArray(forKey: Key.disabledAlerts) ?? []).compactMap(AlertKind.init))
            .subtracting([.linkCleaned])
        cleansLinks = defaults.object(forKey: Key.linkCleaned) as? Bool ?? false
        keepsClipboard = defaults.object(forKey: Key.keepsClipboard) as? Bool ?? false
        hiddenTabs = Set((defaults.stringArray(forKey: Key.hiddenTabs) ?? []).compactMap(ModuleID.init))
            .subtracting([.home])
        prayerCity = defaults.string(forKey: Key.prayerCity).flatMap(PrayerCity.city(id:)) ?? .cairo
        prayerMethod = defaults.string(forKey: Key.prayerMethod).flatMap(PrayerMethod.init) ?? .egyptian
        asrRule = defaults.string(forKey: Key.asrRule).flatMap(AsrRule.init) ?? .standard
        prayerPill = defaults.string(forKey: Key.prayerPill).flatMap(PrayerPillSetting.init) ?? .last30
        radioVolume = min(max(defaults.object(forKey: Key.radioVolume) as? Double ?? 0.7, 0), 1)
        // Read as objects: `data(forKey:)` would pass by a stand-in store that overrides only this.
        switch defaults.string(forKey: Key.prayerSound) {
        case "none":
            prayerSound = .silent
        case "file":
            if let data = defaults.object(forKey: Key.prayerSoundFile) as? Data {
                let name = defaults.string(forKey: Key.prayerSoundName) ?? ""
                prayerSound = .file(bookmark: data, name: name)
            } else {
                prayerSound = .standard
            }
        default:
            prayerSound = .standard
        }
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
        guard kind != .linkCleaned else {
            cleansLinks = on
            return
        }
        if on { disabledAlerts.remove(kind) } else { disabledAlerts.insert(kind) }
    }

    public func isShown(_ tab: ModuleID) -> Bool { !hiddenTabs.contains(tab) }

    public func set(_ tab: ModuleID, shown: Bool) {
        if shown { hiddenTabs.remove(tab) } else { hiddenTabs.insert(tab) }
    }
}
