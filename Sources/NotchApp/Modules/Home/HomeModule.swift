import NotchCore
import Observation
import SwiftUI

/// The clock, and a card from every feature that has something to show.
@Observable
final class HomeModule: NotchModule {
    let id = ModuleID.home
    let tab: ModuleTab? = ModuleTab(symbol: "house", titleKey: "tab.title", table: "Home", tint: .yellow)
    @ObservationIgnored private let l10n: L10n
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let features: [any NotchModule]
    /// Set for snapshots. Otherwise the clock follows the time.
    @ObservationIgnored private let fixedDate: Date?

    init(context: ModuleContext, features: [any NotchModule], fixedDate: Date? = nil) {
        l10n = context.l10n
        settings = context.settings
        self.features = features
        self.fixedDate = fixedDate
    }

    func makeTabView() -> AnyView {
        AnyView(HomeView(features: features, settings: settings, fixedDate: fixedDate))
    }
}
