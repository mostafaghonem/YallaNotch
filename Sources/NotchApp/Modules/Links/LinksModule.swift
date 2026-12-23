import Foundation
import NotchCore

/// Cleaned links: no tab and no card, only the alert that offers the undo. The shared watcher
/// decides what happens to the clipboard.
final class LinksModule: NotchModule {
    let id = ModuleID.links
    private let context: ModuleContext
    private let clipboard: SharedClipboard

    init(context: ModuleContext, clipboard: SharedClipboard? = nil) {
        self.context = context
        self.clipboard = clipboard ?? SharedClipboard(settings: context.settings)
    }

    func start() {
        clipboard.linkCleaned = { [weak self] in self?.announce($0) }
        clipboard.start()
    }

    func stop() {
        clipboard.stop()
    }

    func alertClicked(_ alert: NotchAlert) -> Bool {
        guard alert.kind == .linkCleaned else { return false }
        // Also true when there is nothing left to undo: the click must not open the panel.
        clipboard.watcher.restore(alert.id)
        return true
    }

    /// Offered only while the latest cleaning can still be undone.
    var menuItem: ModuleMenuItem? {
        guard let id = clipboard.watcher.restorable else { return nil }
        return ModuleMenuItem(title: context.l10n("menu.restore", table: "Links")) { [weak watcher = clipboard.watcher] in
            watcher?.restore(id)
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
}
