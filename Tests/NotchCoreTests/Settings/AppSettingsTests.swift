import Foundation
import Testing
@testable import NotchCore

@MainActor
struct AppSettingsTests {
    /// Runs `body` with empty defaults stored in a temporary file, never in the user's preferences.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = FileManager.default.temporaryDirectory
            .appendingPathComponent("notch-tests-\(UUID().uuidString)").path
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(atPath: suite + ".plist")
        }
        try body(defaults)
    }

    private let keys = [
        "settings.theme", "settings.language", "settings.opensOnHover",
        "settings.showsOnAllDisplays", "settings.disabledPills", "settings.disabledAlerts",
        "settings.hiddenTabs", "settings.linkCleaned", "settings.keepsClipboard",
    ]

    private func expectDefaultValues(_ settings: AppSettings) {
        #expect(settings.theme == .black)
        #expect(settings.language == .system)
        #expect(settings.opensOnHover)
        #expect(settings.showsOnAllDisplays)
        #expect(settings.disabledPills == [])
        // Link cleaning changes the clipboard, so it alone starts off.
        #expect(settings.disabledAlerts == [.linkCleaned])
        #expect(!settings.isOn(.linkCleaned))
        #expect(!settings.clipboardAccessRefused)
        #expect(!settings.keepsClipboard)
        #expect(settings.hiddenTabs == [])
    }

    @Test func emptyStoreGivesDefaultsAndWritesNothing() throws {
        try withDefaults { defaults in
            expectDefaultValues(AppSettings(defaults: defaults))
            for key in keys { #expect(defaults.object(forKey: key) == nil) }
        }
    }

    /// Hiding the tab stops the history as its switch does.
    @Test(arguments: [(false, false), (false, true), (true, false), (true, true)])
    func theClipboardHistoryIsKeptOnlyWhileSwitchedOnAndShown(isOn: Bool, isShown: Bool) throws {
        try withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            settings.keepsClipboard = isOn
            settings.set(.clipboard, shown: isShown)
            #expect(settings.keepsClipboardHistory == (isOn && isShown))
        }
    }

    @Test func theRadioVolumeIsKeptBetweenNoneAndFull() throws {
        try withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            #expect(settings.radioVolume == 0.7)
            #expect(defaults.object(forKey: "settings.radio.volume") == nil)
            settings.radioVolume = 0.25
            #expect(AppSettings(defaults: defaults).radioVolume == 0.25)
            settings.radioVolume = 4
            #expect(settings.radioVolume == 1)
            settings.radioVolume = -1
            #expect(AppSettings(defaults: defaults).radioVolume == 0)
            defaults.set("loud", forKey: "settings.radio.volume")
            #expect(AppSettings(defaults: defaults).radioVolume == 0.7)
        }
    }

    @Test func everyPropertyPersistsUnderItsKey() throws {
        try withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            settings.theme = .glass
            settings.language = .arabic
            settings.opensOnHover = false
            settings.showsOnAllDisplays = false
            settings.disabledPills = [.music]
            settings.disabledAlerts = [.lowBattery, .charging]
            settings.hiddenTabs = [.tray, .camera]
            settings.keepsClipboard = true

            #expect(defaults.string(forKey: "settings.theme") == "glass")
            #expect(defaults.string(forKey: "settings.language") == "arabic")
            #expect(defaults.object(forKey: "settings.opensOnHover") as? Bool == false)
            #expect(defaults.object(forKey: "settings.showsOnAllDisplays") as? Bool == false)
            #expect(defaults.stringArray(forKey: "settings.disabledPills") == ["music"])
            #expect(defaults.stringArray(forKey: "settings.disabledAlerts") == ["charging", "lowBattery"])
            #expect(defaults.stringArray(forKey: "settings.hiddenTabs") == ["camera", "tray"])

            let reloaded = AppSettings(defaults: defaults)
            #expect(reloaded.keepsClipboard)
            #expect(reloaded.theme == .glass)
            #expect(reloaded.language == .arabic)
            #expect(!reloaded.opensOnHover)
            #expect(!reloaded.showsOnAllDisplays)
            #expect(reloaded.disabledPills == [.music])
            #expect(reloaded.disabledAlerts == [.lowBattery, .charging, .linkCleaned])
            #expect(reloaded.hiddenTabs == [.tray, .camera])
        }
    }

    @Test func unknownValuesFallBackToDefaults() throws {
        try withDefaults { defaults in
            defaults.set("purple", forKey: "settings.theme")
            defaults.set("french", forKey: "settings.language")
            defaults.set(["weather"], forKey: "settings.disabledPills")
            defaults.set(["rain"], forKey: "settings.disabledAlerts")
            defaults.set(["weather"], forKey: "settings.hiddenTabs")
            expectDefaultValues(AppSettings(defaults: defaults))
        }
    }

    @Test func corruptValuesFallBackToDefaults() throws {
        try withDefaults { defaults in
            for key in keys { defaults.set(Data([0xFF]), forKey: key) }
            expectDefaultValues(AppSettings(defaults: defaults))
        }
    }

    @Test func unknownSetMembersAreIgnoredAndKnownOnesKept() throws {
        try withDefaults { defaults in
            defaults.set(["weather", "timer"], forKey: "settings.disabledPills")
            #expect(AppSettings(defaults: defaults).disabledPills == [.timer])
        }
    }

    @Test func homeIsNeverHidden() throws {
        try withDefaults { defaults in
            defaults.set(["home", "music", "weather"], forKey: "settings.hiddenTabs")
            let settings = AppSettings(defaults: defaults)
            #expect(settings.hiddenTabs == [.music])
            settings.hiddenTabs = [.home, .timer]
            #expect(settings.hiddenTabs == [.timer])
            #expect(defaults.stringArray(forKey: "settings.hiddenTabs") == ["timer"])
            settings.set(.home, shown: false)
            #expect(settings.isShown(.home))
            #expect(settings.hiddenTabs == [.timer])
        }
    }

    @Test func everyTabButHomeAndTheTablessBatteryHasASwitch() {
        #expect(ModuleID.hideableTabs == [
            .music, .timer, .calendar, .tasks, .prayer, .tray, .clipboard, .notes, .camera, .sessions, .quickSettings,
        ])
        #expect(Set(ModuleID.hideableTabs) == Set(ModuleID.allCases).subtracting([.home, .battery, .links]))
    }

    @Test func choicesAreInTheirDeclaredOrder() {
        #expect(ModuleID.allCases == [
            .home, .music, .timer, .calendar, .tray, .camera, .battery, .tasks, .prayer, .sessions, .links,
            .clipboard, .notes, .quickSettings,
        ])
        #expect(ThemeID.allCases == [.black, .white, .glass])
        #expect(LanguageChoice.allCases == [.system, .english, .arabic])
    }
}

@MainActor
struct ActivitySwitchTests {
    private func settings() throws -> (AppSettings, () -> Void) {
        let suite = FileManager.default.temporaryDirectory
            .appendingPathComponent("notch-tests-\(UUID().uuidString)").path
        let defaults = try #require(UserDefaults(suiteName: suite))
        return (AppSettings(defaults: defaults), {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(atPath: suite + ".plist")
        })
    }

    @Test(arguments: PillKind.allCases)
    func eachPillSwitchesOnItsOwn(kind: PillKind) throws {
        let (settings, clean) = try settings()
        defer { clean() }
        #expect(settings.isOn(kind))
        settings.set(kind, on: false)
        #expect(settings.disabledPills == [kind])
        #expect(!settings.isOn(kind))
        settings.set(kind, on: true)
        #expect(settings.disabledPills == [])
    }

    @Test(arguments: ModuleID.hideableTabs)
    func eachTabSwitchesOnItsOwn(tab: ModuleID) throws {
        let (settings, clean) = try settings()
        defer { clean() }
        #expect(settings.isShown(tab))
        settings.set(tab, shown: false)
        #expect(settings.hiddenTabs == [tab])
        #expect(!settings.isShown(tab))
        settings.set(tab, shown: true)
        #expect(settings.hiddenTabs == [])
    }

    @Test(arguments: AlertKind.allCases.filter { $0 != .linkCleaned })
    func eachAlertSwitchesOnItsOwn(kind: AlertKind) throws {
        let (settings, clean) = try settings()
        defer { clean() }
        #expect(settings.isOn(kind))
        settings.set(kind, on: false)
        #expect(settings.disabledAlerts == [kind, .linkCleaned])
        #expect(!settings.isOn(kind))
        settings.set(kind, on: true)
        #expect(settings.disabledAlerts == [.linkCleaned])
    }
}

/// Link cleaning changes the clipboard, so only an explicit yes turns it on.
@MainActor
struct LinkSwitchTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = FileManager.default.temporaryDirectory
            .appendingPathComponent("notch-tests-\(UUID().uuidString)").path
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(atPath: suite + ".plist")
        }
        try body(defaults)
    }

    @Test func isOffWithNothingStored() throws {
        try withDefaults { defaults in
            #expect(!AppSettings(defaults: defaults).isOn(.linkCleaned))
        }
    }

    /// A list stored by a version that had no link cleaning does not name it.
    @Test(arguments: [[], ["charging"], ["charging", "lowBattery", "timerFinished", "taskStarted", "prayerTime"]])
    func isOffWithAnOlderListOfDisabledAlerts(stored: [String]) throws {
        try withDefaults { defaults in
            defaults.set(stored, forKey: "settings.disabledAlerts")
            #expect(!AppSettings(defaults: defaults).isOn(.linkCleaned))
        }
    }

    @Test func staysAsSetAfterAReload() throws {
        try withDefaults { defaults in
            defaults.set(["charging"], forKey: "settings.disabledAlerts")
            let settings = AppSettings(defaults: defaults)
            settings.set(.linkCleaned, on: true)
            #expect(settings.isOn(.linkCleaned))
            #expect(!settings.disabledAlerts.contains(.linkCleaned))
            #expect(defaults.object(forKey: "settings.linkCleaned") as? Bool == true)
            let reloaded = AppSettings(defaults: defaults)
            #expect(reloaded.isOn(.linkCleaned))
            #expect(!reloaded.isOn(.charging))

            reloaded.set(.linkCleaned, on: false)
            #expect(reloaded.disabledAlerts == [.charging, .linkCleaned])
            #expect(!AppSettings(defaults: defaults).isOn(.linkCleaned))
            // The list of what is off never carries it: its own key alone decides.
            #expect(defaults.stringArray(forKey: "settings.disabledAlerts") == ["charging"])
        }
    }

    @Test func settingTheListNeverTurnsItOn() throws {
        try withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            settings.disabledAlerts = [.charging]
            #expect(!settings.isOn(.linkCleaned))
            settings.set(.charging, on: true)
            #expect(!settings.isOn(.linkCleaned))
        }
    }

    @Test func refusedAccessIsNotStored() throws {
        try withDefaults { defaults in
            AppSettings(defaults: defaults).clipboardAccessRefused = true
            #expect(!AppSettings(defaults: defaults).clipboardAccessRefused)
        }
    }
}
