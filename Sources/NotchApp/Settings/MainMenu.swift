import AppKit

/// The app is an accessory, so this menu bar is never seen. It is here for its key equivalents,
/// which AppKit matches on any keyboard layout.
enum MainMenu {
    static func make(l10n: L10n) -> NSMenu {
        let menu = NSMenu()
        let file = NSMenu(title: l10n("menu.file", table: "Settings"))
        file.addItem(
            withTitle: l10n("menu.close", table: "Settings"),
            action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: file.title, action: nil, keyEquivalent: "").submenu = file
        return menu
    }
}
