import Foundation
import NotchCore

/// Owns the objects that live as long as the app.
final class AppModel {
    private let settings: AppSettings
    private let displays: DisplayCoordinator

    #if DEBUG
    private var demo: Task<Void, Never>?
    #endif

    init() {
        settings = AppSettings(defaults: .standard)
        displays = DisplayCoordinator(settings: settings)
    }

    func start() {
        displays.start()
        #if DEBUG
        runDemos(arguments: ProcessInfo.processInfo.arguments)
        #endif
    }

    func stop() {
        #if DEBUG
        demo?.cancel()
        #endif
        displays.stop()
    }

    #if DEBUG
    /// `--demo-pill` and `--demo-alert` show states that no module can produce yet.
    private func runDemos(arguments: [String]) {
        if arguments.contains("--demo-pill") {
            displays.activePill = .timer
        }
        guard arguments.contains("--demo-alert") else { return }
        demo = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.displays.post(NotchAlert(
                kind: .charging, symbol: "bolt.fill",
                message: Bundle.main.localizedString(forKey: "demo.alert", value: nil, table: "Shell"),
                trailing: 0.8.formatted(.percent), tint: .positive, createdAt: Date()))
        }
    }
    #endif
}
