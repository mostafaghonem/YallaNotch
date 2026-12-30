#if DEBUG
import AppKit
import NotchCore
import SwiftUI

/// The settings window in each pane and state. Its login item is a stand-in: the real one would
/// change the user's login items.
enum SettingsSnapshots {
    enum Appearance: CaseIterable {
        case light, dark

        var name: NSAppearance.Name { self == .light ? .aqua : .darkAqua }
    }

    struct Scene {
        let name: String
        let pane: SettingsPane
        var connection = MCPStatus.off
        var login = LoginItemStatus.off
        var failsToSwitch = false
        var accessibility = ForcedAccessibility()
        /// How far down a pane taller than the window is photographed, from 0 to 1.
        var scroll = 0.0
        /// What the Prayer pane is told of the sound file, which is never opened.
        var canPlay = false
        var adjust: (AppSettings) -> Void = { _ in }
    }

    static let scenes: [Scene] = [
        Scene(name: "general-off", pane: .general),
        Scene(name: "general-on", pane: .general, login: .on) {
            $0.opensOnHover = false
            $0.showsOnAllDisplays = false
        },
        Scene(name: "general-approval", pane: .general, login: .requiresApproval),
        Scene(name: "general-not-found", pane: .general, login: .notFound),
        Scene(name: "general-error", pane: .general, failsToSwitch: true),
        Scene(name: "appearance-black", pane: .appearance),
        Scene(name: "appearance-white", pane: .appearance) { $0.theme = .white },
        Scene(name: "appearance-glass", pane: .appearance) { $0.theme = .glass },
        Scene(
            name: "appearance-contrast", pane: .appearance,
            accessibility: ForcedAccessibility(increasedContrast: true)) { $0.theme = .glass },
        Scene(
            name: "appearance-reduced", pane: .appearance,
            accessibility: ForcedAccessibility(reducedTransparency: true)) { $0.theme = .glass },
        Scene(name: "activities", pane: .activities),
        Scene(name: "activities-middle", pane: .activities, scroll: 0.5),
        Scene(name: "activities-end", pane: .activities, scroll: 1),
        Scene(name: "activities-off", pane: .activities) {
            $0.disabledPills = [.music]
            $0.disabledAlerts = [.charging, .timerFinished]
        },
        Scene(name: "activities-end-off", pane: .activities, scroll: 1) {
            $0.disabledAlerts = [.prayerTime]
            $0.hiddenTabs = [.camera, .sessions]
        },
        Scene(name: "activities-links-off", pane: .activities, scroll: 0.62),
        Scene(name: "activities-links-on", pane: .activities, scroll: 0.62) {
            $0.set(.linkCleaned, on: true)
        },
        Scene(name: "activities-links-refused", pane: .activities, scroll: 0.62) {
            $0.set(.linkCleaned, on: true)
            $0.clipboardAccessRefused = true
        },
        Scene(name: "prayer", pane: .prayer),
        Scene(name: "prayer-end", pane: .prayer, scroll: 1),
        Scene(name: "prayer-file", pane: .prayer, scroll: 1, canPlay: true) {
            $0.prayerSound = .file(bookmark: Data(), name: "Adhan.mp3")
            $0.prayerCity = PrayerCity.city(id: "sharm-el-sheikh") ?? .cairo
            $0.prayerMethod = .dubai
            $0.asrRule = .hanafi
            $0.prayerPill = .always
        },
        Scene(name: "prayer-missing", pane: .prayer, scroll: 1) {
            $0.prayerSound = .file(bookmark: Data(), name: "A very long recording of the adhan from Makkah.mp3")
        },
        Scene(name: "connections-off", pane: .connections),
        Scene(name: "connections-ready", pane: .connections, connection: .ready),
        Scene(name: "connections-ready-end", pane: .connections, connection: .ready, scroll: 1),
        Scene(name: "connections-failed", pane: .connections, connection: .failed),
        Scene(name: "about", pane: .about),
        Scene(name: "about-end", pane: .about, scroll: 1),
    ]

    static func window(_ scene: Scene, appearance: Appearance, language: LanguageChoice, region: Locale) -> NSWindow {
        let settings = AppSettings(defaults: BlankDefaults())
        settings.language = language
        scene.adjust(settings)
        let connection = MCPConnection(
            settings: settings,
            listen: { _ in
                if scene.connection == .failed { throw MCPFailure.unavailable }
            },
            close: {}, perform: { _ in .failure(.unavailable) }, clearAlerts: {})
        if scene.connection != .off { connection.setEnabled(true) }
        let controller = SettingsWindow(
            settings: settings, l10n: L10n(settings: settings, baseLocale: region),
            connection: connection,
            loginItem: StandInLoginItem(status: scene.login, fails: scene.failsToSwitch),
            executable: URL(fileURLWithPath: "/Applications/YallaNotch.app/Contents/MacOS/YallaNotch"))
        controller.pane.pane = scene.pane
        let playable = scene.canPlay
        controller.canPlay = { _ in playable }
        controller.accessibility = scene.accessibility
        controller.photographed = true
        let window = controller.makeWindow()
        window.appearance = NSAppearance(named: appearance.name)
        controller.relabel()
        if scene.failsToSwitch { controller.login.setOn(true) }
        return window
    }
}

private final class StandInLoginItem: LoginItemService {
    let status: LoginItemStatus
    private let fails: Bool

    init(status: LoginItemStatus, fails: Bool) {
        self.status = status
        self.fails = fails
    }

    func register() throws {
        if fails { throw CocoaError(.featureUnsupported) }
    }

    func unregister() throws {}
    func openSystemSettings() {}
}
#endif
