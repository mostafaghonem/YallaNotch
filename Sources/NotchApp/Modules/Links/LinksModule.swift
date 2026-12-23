import AppKit
import NotchCore

/// Cleaned links: no tab and no card, only the alert that offers the undo. `LinkCleanup` decides
/// what happens to the clipboard; this gives it the switch, the timer and the sleeping Mac. With
/// the switch off the general pasteboard is not even named.
final class LinksModule: NotchModule {
    let id = ModuleID.links
    private let context: ModuleContext
    private let open: () -> any Clipboard
    private var cleanup: LinkCleanup?
    private var observers: [Task<Void, Never>] = []
    private var screenLock: ScreenLockObserver?

    /// The pasteboard is opened only once the switch is on.
    init(context: ModuleContext, open: @escaping () -> any Clipboard = { SystemClipboard(name: .general) }) {
        self.context = context
        self.open = open
    }

    func start() {
        guard cleanup == nil else { return }
        let cleanup = LinkCleanup(
            open: open, now: { Date() }, every: Self.everySecond,
            cleaned: { [weak self] in self?.announce($0) },
            refused: { [settings = context.settings] in settings.clipboardAccessRefused = $0 })
        self.cleanup = cleanup

        observe(NSWorkspace.willSleepNotification) { $0.set(.asleep, true) }
        observe(NSWorkspace.didWakeNotification) { $0.set(.asleep, false) }
        observe(NSWorkspace.screensDidSleepNotification) { $0.set(.displayAsleep, true) }
        observe(NSWorkspace.screensDidWakeNotification) { $0.set(.displayAsleep, false) }
        observe(NSWorkspace.sessionDidResignActiveNotification) { $0.set(.userSwitched, true) }
        observe(NSWorkspace.sessionDidBecomeActiveNotification) { $0.set(.userSwitched, false) }
        screenLock = ScreenLockObserver { [weak cleanup] in cleanup?.set(.locked, $0) }
        // Back from System Settings, where the answer to macOS's question can be changed.
        observe(NSApplication.didBecomeActiveNotification, in: .default) { $0.refreshAccess() }

        let changes = Observations { [settings = context.settings] in settings.isOn(.linkCleaned) }
        observers.append(Task { [weak cleanup] in
            for await isOn in changes {
                cleanup?.setOn(isOn)
            }
        })
    }

    func stop() {
        observers.forEach { $0.cancel() }
        observers = []
        screenLock = nil
        cleanup?.setOn(false)
        cleanup = nil
    }

    func alertClicked(_ alert: NotchAlert) -> Bool {
        guard alert.kind == .linkCleaned else { return false }
        // Also true when there is nothing left to undo: the click must not open the panel.
        cleanup?.restore(alert.id)
        return true
    }

    /// Offered only while the latest cleaning can still be undone.
    var menuItem: ModuleMenuItem? {
        guard let cleanup, let id = cleanup.restorable else { return nil }
        return ModuleMenuItem(title: context.l10n("menu.restore", table: "Links")) { [weak cleanup] in
            cleanup?.restore(id)
        }
    }

    /// The link itself is not shown.
    func notchAlert(id: UUID = UUID(), now: Date) -> NotchAlert {
        NotchAlert(
            id: id, kind: .linkCleaned, symbol: "link", message: context.l10n("alert.cleaned", table: "Links"),
            trailing: context.l10n("alert.undo", table: "Links"), tint: .neutral, createdAt: now,
            handlesClick: true, trailingIsAction: true)
    }

    private func announce(_ id: UUID) {
        context.postAlert(notchAlert(id: id, now: Date()))
    }

    /// Loosely timed, so that the Mac can gather its wake-ups.
    private static func everySecond(_ action: @escaping @MainActor () -> Void) -> LinkCleanup.Cancel {
        let timer = Task {
            while (try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(500))) != nil {
                action()
            }
        }
        return { timer.cancel() }
    }

    private func observe(
        _ name: Notification.Name, in center: NotificationCenter = NSWorkspace.shared.notificationCenter,
        action: @escaping (LinkCleanup) -> Void
    ) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let cleanup = self?.cleanup else { return }
                action(cleanup)
            }
        })
    }
}
