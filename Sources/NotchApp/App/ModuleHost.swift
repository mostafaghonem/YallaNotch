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
    @ObservationIgnored private var visibleTab: ModuleID?
    @ObservationIgnored private var pins = 0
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

    var currentTab: ModuleID {
        modules.contains { $0.id == selectedTab && $0.tab != nil } ? selectedTab : .home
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

    var isPinned: Bool { pins > 0 }

    func select(_ tab: ModuleID) {
        guard modules.contains(where: { $0.id == tab && $0.tab != nil }) else { return }
        selectedTab = tab
        updateVisibility()
    }

    func setSurfaceExpanded(_ expanded: Bool) {
        isSurfaceExpanded = expanded
        updateVisibility()
    }

    func setPinned(_ pinned: Bool) {
        let wasPinned = isPinned
        pins = max(0, pins + (pinned ? 1 : -1))
        if isPinned != wasPinned { pinningChanged?(isPinned) }
    }

    /// Tells the module whose tab is on screen, and the one whose tab no longer is.
    private func updateVisibility() {
        let visible = isSurfaceExpanded ? currentTab : nil
        guard visible != visibleTab else { return }
        let old = visibleTab
        visibleTab = visible
        modules.first { $0.id == old }?.tabVisibilityChanged(false)
        modules.first { $0.id == visible }?.tabVisibilityChanged(true)
    }
}
