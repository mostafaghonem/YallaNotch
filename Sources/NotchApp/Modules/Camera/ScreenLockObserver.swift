import Foundation

/// Calls `changed` when the screen is locked and unlocked. macOS has no public notification for
/// this: these two distributed ones are undocumented. Should they never arrive, nothing else
/// changes. Selectors, because only they can ask for delivery while the app is not active, which
/// this app never is and AppKit otherwise holds distributed notifications back.
final class ScreenLockObserver: NSObject {
    private let changed: (_ isLocked: Bool) -> Void

    init(changed: @escaping (_ isLocked: Bool) -> Void) {
        self.changed = changed
        super.init()
        observe("com.apple.screenIsLocked", #selector(locked))
        observe("com.apple.screenIsUnlocked", #selector(unlocked))
    }

    isolated deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    private func observe(_ name: String, _ selector: Selector) {
        DistributedNotificationCenter.default().addObserver(
            self, selector: selector, name: Notification.Name(name), object: nil,
            suspensionBehavior: .deliverImmediately)
    }

    // Delivered on the main run loop, where the observer was added.
    @objc private func locked() { changed(true) }
    @objc private func unlocked() { changed(false) }
}
