import AppKit
import NotchCore

/// The tiles that do something once, with Apple's own apps and tools.
final class SystemActions: QuickActions {
    func run(_ action: QuickAction) {
        switch action {
        case .screenshot: open("/System/Applications/Utilities/Screenshot.app")
        case .screenSaver: open("/System/Library/CoreServices/ScreenSaverEngine.app")
        case .displayOff:
            let pmset = Process()
            pmset.executableURL = URL(filePath: "/usr/bin/pmset")
            pmset.arguments = ["displaysleepnow"]
            try? pmset.run()
        }
    }

    private func open(_ path: String) {
        NSWorkspace.shared.openApplication(
            at: URL(filePath: path), configuration: NSWorkspace.OpenConfiguration())
    }
}
