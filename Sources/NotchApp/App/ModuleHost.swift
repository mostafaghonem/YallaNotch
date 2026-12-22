import NotchCore
import Observation

/// The modules and what every display shares about them: the selected tab, the pill and the pins.
@Observable
final class ModuleHost {
    let settings: AppSettings
    let l10n: L10n
    private(set) var modules: [any NotchModule] = []
    private var selectedTab = ModuleID.home
    @ObservationIgnored private var isSurfaceExpanded = false
    @ObservationIgnored private var visibility = TabVisibility()
    @ObservationIgnored private var pins = PinCount()
    @ObservationIgnored var pinningChanged: ((_ isPinned: Bool) -> Void)?
    @ObservationIgnored var openSettings: () -> Void = {}

    #if DEBUG
    /// `--demo-pill`: a pill that no module provides yet.
    var demoPill: ModulePill?
    #endif

    init(settings: AppSettings, l10n: L10n) {
        self.settings = settings
        self.l10n = l10n
    }

    func install(_ modules: [any NotchModule]) {
        self.modules = modules
    }

    /// The modules whose tab is offered: those that have one and are not hidden.
    var tabModules: [any NotchModule] {
        modules.filter { $0.tab != nil && settings.isShown($0.id) }
    }

    var currentTab: ModuleID {
        TabMemory.shown(selectedTab, offered: tabModules.map(\.id))
    }

    /// The pill to show, which the settings may switch off kind by kind.
    var pill: ModulePill? {
        var pills = modules.compactMap(\.pill)
        #if DEBUG
        if let demoPill { pills.append(demoPill) }
        #endif
        let candidates = pills.map { PillCandidate(kind: $0.kind, activatedAt: $0.activatedAt) }
        let kind = PillResolver.resolve(candidates, disabled: settings.disabledPills)
        return pills.first { $0.kind == kind }
    }

    var isPinned: Bool { pins.isPinned }

    /// Ignored when the tab is not offered.
    func select(_ tab: ModuleID) {
        guard tabModules.contains(where: { $0.id == tab }) else { return }
        selectedTab = tab
        updateVisibility()
    }

    /// The tab an alert names, or Home when that one is not offered.
    func selectForAlert(_ tab: ModuleID) {
        selectedTab = TabMemory.shown(tab, offered: tabModules.map(\.id))
        updateVisibility()
    }

    /// Offers a clicked alert to each module until one deals with it.
    func alertClicked(_ alert: NotchAlert) -> Bool {
        modules.contains { $0.alertClicked(alert) }
    }

    func setSurfaceExpanded(_ expanded: Bool) {
        selectedTab = TabMemory.tab(selectedTab, wasExpanded: isSurfaceExpanded, isExpanded: expanded)
        isSurfaceExpanded = expanded
        updateVisibility()
    }

    func setPinned(_ pinned: Bool) {
        if pins.set(pinned) { pinningChanged?(isPinned) }
    }

    /// Call when something other than a selection may have changed what is on screen, such as a
    /// tab that was hidden. Tells the module whose tab is on screen, and the one whose tab no longer is.
    private func updateVisibility() {
        guard let change = visibility.update(tab: currentTab, isExpanded: isSurfaceExpanded) else { return }
        modules.first { $0.id == change.hidden }?.tabVisibilityChanged(false)
        modules.first { $0.id == change.shown }?.tabVisibilityChanged(true)
    }
}
