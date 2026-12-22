import AppKit
import NotchCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !isAlreadyRunning else {
            NSApp.terminate(nil)
            return
        }
        let model = AppModel()
        self.model = model
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
    }

    private var isAlreadyRunning: Bool {
        guard let identifier = Bundle.main.bundleIdentifier else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .contains { $0 != NSRunningApplication.current && !$0.isTerminated }
    }
}
