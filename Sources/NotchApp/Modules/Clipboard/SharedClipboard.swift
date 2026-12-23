import AppKit
import NotchCore

/// What link cleaning and the clipboard history share: the watcher, with the switches, the timer and
/// the sleeping Mac given to it. With link cleaning off, and the history off or its tab hidden, the
/// general pasteboard is not even named.
final class SharedClipboard {
    private let settings: AppSettings
    private let open: () -> any Clipboard
    private var observers: [Task<Void, Never>] = []
    private var screenLock: ScreenLockObserver?
    /// Told when a link has been cleaned, with the id that brings the original back.
    var linkCleaned: (UUID) -> Void = { _ in }

    private(set) lazy var watcher = ClipboardWatcher(
        open: open, now: { Date() }, every: { Self.everySecond($0) },
        cleaned: { [weak self] in self?.linkCleaned($0) },
        refused: { [settings] in settings.clipboardAccessRefused = $0 })

    /// The pasteboard is opened only once a switch is on.
    init(settings: AppSettings, open: @escaping () -> any Clipboard = { SystemClipboard(name: .general) }) {
        self.settings = settings
        self.open = open
    }

    /// Both modules call it: the second time does nothing.
    func start() {
        guard observers.isEmpty else { return }

        observe(NSWorkspace.willSleepNotification) { $0.set(.asleep, true) }
        observe(NSWorkspace.didWakeNotification) { $0.set(.asleep, false) }
        observe(NSWorkspace.screensDidSleepNotification) { $0.set(.displayAsleep, true) }
        observe(NSWorkspace.screensDidWakeNotification) { $0.set(.displayAsleep, false) }
        observe(NSWorkspace.sessionDidResignActiveNotification) { $0.set(.userSwitched, true) }
        observe(NSWorkspace.sessionDidBecomeActiveNotification) { $0.set(.userSwitched, false) }
        screenLock = ScreenLockObserver { [weak self] in self?.watcher.set(.locked, $0) }
        // Back from System Settings, where the answer to macOS's question can be changed.
        observe(NSApplication.didBecomeActiveNotification, in: .default) { $0.refreshAccess() }

        let changes = Observations { [settings] in
            (cleans: settings.isOn(.linkCleaned), keeps: settings.keepsClipboardHistory)
        }
        observers.append(Task { [weak self] in
            for await on in changes {
                self?.watcher.setCleansLinks(on.cleans)
                self?.watcher.setKeepsHistory(on.keeps)
            }
        })
    }

    /// Also forgets the history.
    func stop() {
        observers.forEach { $0.cancel() }
        observers = []
        screenLock = nil
        watcher.setCleansLinks(false)
        watcher.setKeepsHistory(false)
    }

    /// Loosely timed, so that the Mac can gather its wake-ups.
    private static func everySecond(_ action: @escaping @MainActor () -> Void) -> ClipboardWatcher.Cancel {
        let timer = Task {
            while (try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(500))) != nil {
                action()
            }
        }
        return { timer.cancel() }
    }

    private func observe(
        _ name: Notification.Name, in center: NotificationCenter = NSWorkspace.shared.notificationCenter,
        action: @escaping (ClipboardWatcher) -> Void
    ) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let watcher = self?.watcher else { return }
                action(watcher)
            }
        })
    }
}
