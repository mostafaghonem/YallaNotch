import Foundation
import NotchCore
import SwiftUI

/// Owns the objects that live as long as the app.
final class AppModel {
    private let connection: MCPConnection
    private let host: ModuleHost
    private let displays: DisplayCoordinator

    #if DEBUG
    private var demo: Task<Void, Never>?
    #endif

    init() {
        let settings = AppSettings(defaults: .standard)
        let l10n = L10n(settings: settings)
        let host = ModuleHost(settings: settings, l10n: l10n)
        let displays = DisplayCoordinator(settings: settings, host: host)
        let actions = MCPActions(host: host, displays: displays)
        var socket: MCPSocket?
        let connection = MCPConnection(
            settings: settings,
            listen: { handler in
                let url = try MCPSocket.endpoint(bundleID: Bundle.main.bundleIdentifier ?? "")
                let listener = MCPSocket(url: url)
                try listener.start(handler)
                socket = listener
            },
            close: {
                socket?.stop()
                socket = nil
            },
            perform: actions.perform, clearAlerts: actions.clearAlerts)
        self.connection = connection
        let settingsWindow = SettingsWindow(settings: settings, l10n: l10n, connection: connection, loginItem: SystemLoginItem())
        self.host = host
        self.displays = displays

        host.openSettings = { settingsWindow.show() }
        host.install(ModuleRegistry.makeModules(context: ModuleContext(
            settings: settings, l10n: l10n,
            postAlert: { [weak displays] in displays?.post($0) },
            retractAlert: { [weak displays] in displays?.retract($0) },
            openTab: { [weak host] in host?.select($0) },
            setPinned: { [weak host] in host?.setPinned($0) },
            closePanel: { [weak displays] in displays?.closeSurfaces() },
            updateAlert: { [weak displays] in displays?.update($0) })))
    }

    func start() {
        host.modules.forEach { $0.start() }
        displays.start()
        connection.start()
        #if DEBUG
        runDemos(arguments: ProcessInfo.processInfo.arguments)
        #endif
    }

    func stop() {
        #if DEBUG
        demo?.cancel()
        #endif
        connection.stop()
        displays.stop()
        host.modules.forEach { $0.stop() }
    }

    #if DEBUG
    /// `--demo-pill` and `--demo-alert` show states that no module can produce yet.
    private func runDemos(arguments: [String]) {
        if arguments.contains("--demo-pill") {
            host.demoPill = ModulePill(
                kind: .timer, activatedAt: Date(),
                leading: AnyView(Image(systemName: "timer")), trailing: AnyView(Image(systemName: "ellipsis")))
        }
        guard arguments.contains("--demo-alert") else { return }
        demo = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self else { return }
            displays.post(NotchAlert(
                kind: .charging, symbol: "bolt.fill", message: host.l10n("demo.alert", table: "Shell"),
                trailing: 0.8.formatted(.percent.locale(host.l10n.locale)), tint: .positive, createdAt: Date(),
                trailingTint: .positive))
        }
    }
    #endif
}
