import NotchCore
import SwiftUI

struct ModuleTab {
    let symbol: String
    let titleKey: String
    let table: String
    /// The feature's own colour.
    let tint: ThemeTint
}

struct ModulePill {
    let kind: PillKind
    let activatedAt: Date
    let leading: AnyView
    let trailing: AnyView
}

struct ModuleContext {
    let settings: AppSettings
    let l10n: L10n
    let postAlert: (NotchAlert) -> Void
    /// Takes back an alert that is waiting or showing, when its news is no longer true.
    let retractAlert: (NotchAlert.ID) -> Void
    /// Selects a tab. It does not open a closed surface.
    let openTab: (ModuleID) -> Void
    /// Keeps the surface open. A module that has two reasons to must combine them itself.
    let setPinned: (Bool) -> Void
    /// Closes the open surface, as Escape does.
    var closePanel: () -> Void = {}
    /// Changes an alert that is waiting or showing, by its id. Nothing happens if it has gone.
    var updateAlert: (NotchAlert) -> Void = { _ in }
}

/// A line a module adds to the notch's right-click menu.
struct ModuleMenuItem {
    let title: String
    let action: () -> Void
}

/// One feature. Implement it in an `@Observable` class: the shell reads these properties in view
/// bodies, so a change shows by itself and nothing has to be announced.
protocol NotchModule: AnyObject {
    var id: ModuleID { get }
    var tab: ModuleTab? { get }             // nil: no tab
    var badge: Int? { get }                 // shown on the tab, nil or 0: hidden
    var headerAccessory: AnyView? { get }   // leading side of the expanded header
    var homeCard: AnyView? { get }          // nil: not on Home
    var pill: ModulePill? { get }           // nil: inactive
    /// Laid under the whole open surface while this module's tab shows, to take drops anywhere on it.
    /// It must let every click through.
    var dropSurface: AnyView? { get }
    /// Offered at the top of the notch's right-click menu, also while the tab is hidden. nil: none.
    /// Read when the menu opens, so the action must do no harm once its reason has passed.
    var menuItem: ModuleMenuItem? { get }
    /// Something the tab has open over itself, which Escape closes before it closes the panel.
    /// Asked only of the tab on screen, and only when nothing is being typed into. nil: nothing.
    var escapeAction: (() -> Void)? { get }
    /// An alert was clicked, of any module, closed or in the open surface. True means this module
    /// dealt with it: the alert goes, and a closed surface stays closed. Answer true only for your
    /// own alerts.
    func alertClicked(_ alert: NotchAlert) -> Bool
    func makeTabView() -> AnyView           // fills Theme.Metrics.contentSize
    func start()
    func stop()
    func tabVisibilityChanged(_ visible: Bool)
}

extension NotchModule {
    var tab: ModuleTab? { nil }
    var badge: Int? { nil }
    var headerAccessory: AnyView? { nil }
    var homeCard: AnyView? { nil }
    var pill: ModulePill? { nil }
    var dropSurface: AnyView? { nil }
    var menuItem: ModuleMenuItem? { nil }
    var escapeAction: (() -> Void)? { nil }
    func alertClicked(_ alert: NotchAlert) -> Bool { false }
    func makeTabView() -> AnyView { AnyView(EmptyView()) }
    func start() {}
    func stop() {}
    func tabVisibilityChanged(_ visible: Bool) {}
}
