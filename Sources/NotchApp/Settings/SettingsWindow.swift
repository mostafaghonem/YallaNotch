import AppKit
import NotchCore
import Observation
import SwiftUI

/// The settings window. It looks like the system's, not like the notch, and follows the app's
/// language while it is open.
final class SettingsWindow {
    private let settings: AppSettings
    private let l10n: L10n
    private let connection: MCPConnection
    private let executable: URL?
    let login: LaunchAtLogin
    let pane = PaneSelection()
    /// Snapshots, which open no file of the user's, replace this.
    var canPlay: @Sendable (Data) async -> Bool = PrayerPlayer.canPlay
    private var window: NSWindow?
    #if DEBUG
    /// Set before the window is made, by snapshots only.
    var accessibility = ForcedAccessibility()
    var photographed = false
    #endif
    private var observers: [Task<Void, Never>] = []

    init(settings: AppSettings, l10n: L10n, connection: MCPConnection,
         loginItem: any LoginItemService, executable: URL? = Bundle.main.executableURL) {
        self.connection = connection
        self.executable = executable
        self.settings = settings
        self.l10n = l10n
        login = LaunchAtLogin(service: loginItem)
        followLanguage()
    }

    isolated deinit {
        observers.forEach { $0.cancel() }
    }

    func show() {
        let window = window ?? makeWindow()
        relabel()
        login.refresh()
        // The app is an accessory, so it must come forward itself.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Internal for the snapshots, which photograph the window without showing it.
    func makeWindow() -> NSWindow {
        #if DEBUG
        let kind = photographed ? PhotographedWindow.self : NSWindow.self
        #else
        let kind = NSWindow.self
        #endif
        let window = kind.init(
            contentRect: NSRect(origin: .zero, size: SettingsView.size),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = SettingsView(
            settings: settings, l10n: l10n, login: login, pane: pane, canPlay: canPlay,
            connection: connection, executable: executable)
        #if DEBUG
        window.contentView = NSHostingView(rootView: view.environment(\.forcedAccessibility, accessibility))
        #else
        window.contentView = NSHostingView(rootView: view)
        #endif
        window.center()
        self.window = window
        // The user may have changed the login item in System Settings meanwhile.
        let keys = NotificationCenter.default
            .notifications(named: NSWindow.didBecomeKeyNotification, object: window).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in keys {
                guard let self else { return }
                login.refresh()
                pane.timesBecameKey += 1
            }
        })
        return window
    }

    /// The title and the menu are AppKit's, so nothing redraws them by itself.
    private func followLanguage() {
        let languages = Observations { [settings] in settings.language }
        observers.append(Task { [weak self] in
            for await _ in languages {
                guard let self else { return }
                relabel()
            }
        })
    }

    func relabel() {
        window?.title = l10n("window.title", table: "Settings")
        NSApp.mainMenu = MainMenu.make(l10n: l10n)
    }
}

extension SettingsWindow {
    /// The pane on screen, kept while the window is closed.
    @Observable
    final class PaneSelection {
        var pane: SettingsPane
        /// What a pane read from outside the app may have changed while the window was away.
        var timesBecameKey = 0

        init(_ pane: SettingsPane = .general) {
            self.pane = pane
        }
    }
}

#if DEBUG
/// A window that is never shown, and yet draws its controls as the one in front would.
private final class PhotographedWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}
#endif
