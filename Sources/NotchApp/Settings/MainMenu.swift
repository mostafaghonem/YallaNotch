import AppKit

/// The app is an accessory, so this menu bar is never seen. It is here for its key equivalents,
/// which AppKit matches on any keyboard layout.
enum MainMenu {
    static func make(l10n: L10n) -> NSMenu {
        let menu = NSMenu()
        add(to: menu, l10n: l10n, "menu.file", [("menu.close", #selector(NSWindow.performClose(_:)), "w")])
        // For the fields of the panel, and the text that can be selected in About.
        add(to: menu, l10n: l10n, "menu.edit", [
            // The responder chain answers these two; AppKit declares no method to name them by.
            ("menu.undo", Selector(("undo:")), "z"),
            ("menu.redo", Selector(("redo:")), "Z"),
            ("menu.cut", #selector(NSText.cut(_:)), "x"),
            ("menu.copy", #selector(NSText.copy(_:)), "c"),
            ("menu.paste", #selector(NSText.paste(_:)), "v"),
            ("menu.selectAll", #selector(NSText.selectAll(_:)), "a"),
        ])
        return menu
    }

    private static func add(
        to menu: NSMenu, l10n: L10n, _ title: String, _ items: [(title: String, action: Selector, key: String)]
    ) {
        let submenu = NSMenu(title: l10n(title, table: "Settings"))
        for item in items {
            submenu.addItem(
                withTitle: l10n(item.title, table: "Settings"), action: item.action, keyEquivalent: item.key)
        }
        menu.addItem(withTitle: submenu.title, action: nil, keyEquivalent: "").submenu = submenu
    }
}
