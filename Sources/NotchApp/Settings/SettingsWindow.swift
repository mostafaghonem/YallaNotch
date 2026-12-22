import AppKit

/// The settings window. Empty until the settings themselves are built.
final class SettingsWindow {
    private let l10n: L10n
    private var window: NSWindow?

    init(l10n: L10n) {
        self.l10n = l10n
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        window.title = l10n("window.title", table: "Settings")
        // The app is an accessory, so it must come forward itself.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 360),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
