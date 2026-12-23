import AppKit
import NotchCore

/// Dark mode and the Dock. Reading asks nobody; changing them sends an Apple event to System
/// Events, off the main thread.
final class SystemDesktop: NSObject, DesktopSettings {
    private static let themeChanged = Notification.Name("AppleInterfaceThemeChangedNotification")

    private var changed: (() -> Void)?
    private var appearance: NSKeyValueObservation?

    func value(_ setting: DesktopSetting) -> Bool? {
        switch setting {
        case .darkMode:
            // The app sets no appearance of its own, so this is the system's.
            return NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        case .dockAutohide:
            let dock = "com.apple.dock" as CFString
            CFPreferencesAppSynchronize(dock)
            return CFPreferencesCopyAppValue("autohide" as CFString, dock) as? Bool ?? false
        }
    }

    func permission() async -> AutomationPermission {
        await Self.determinePermission()
    }

    func set(_ setting: DesktopSetting, to value: Bool) async -> SendResult {
        let status = await Self.send(setting, value)
        guard status == OSStatus(procNotFound) else { return SystemEvents.result(of: status) }
        // Unlike a script, a plain event does not start its target.
        guard await launchSystemEvents() else { return .failed }
        return SystemEvents.result(of: await Self.send(setting, value))
    }

    private func launchSystemEvents() async -> Bool {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        let app = URL(filePath: "/System/Library/CoreServices/System Events.app")
        return (try? await NSWorkspace.shared.openApplication(at: app, configuration: configuration)) != nil
    }

    // Both may wait for the user's answer to macOS's question, so neither is on the main thread.

    @concurrent
    private nonisolated static func determinePermission() async -> AutomationPermission {
        let target = NSAppleEventDescriptor(bundleIdentifier: SystemEvents.bundleIdentifier)
        guard let address = target.aeDesc else { return .unknown }
        return SystemEvents.permission(
            of: AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, false))
    }

    @concurrent
    private nonisolated static func send(_ setting: DesktopSetting, _ value: Bool) async -> OSStatus {
        do {
            let reply = try SystemEvents.event(setting, value: value)
                .sendEvent(options: [.waitForReply], timeout: 5)
            // What System Events itself made of it.
            return reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? noErr
        } catch {
            return OSStatus((error as NSError).code)
        }
    }

    // MARK: Listening

    func watch(_ changed: @escaping () -> Void) {
        stopWatching()
        self.changed = changed
        // At once: this app is never the active one, and the default would hold the news back.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(somethingChanged), name: Self.themeChanged, object: nil,
            suspensionBehavior: .deliverImmediately)
        // The notification can come before the app's appearance has followed.
        appearance = NSApplication.shared.observe(\.effectiveAppearance) { @Sendable [weak self] _, _ in
            Task { @MainActor in self?.changed?() }
        }
    }

    func stopWatching() {
        DistributedNotificationCenter.default().removeObserver(self)
        appearance = nil
        changed = nil
    }

    @objc private func somethingChanged() {
        changed?()
    }
}
