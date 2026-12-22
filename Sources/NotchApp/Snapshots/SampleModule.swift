#if DEBUG
import NotchCore
import SwiftUI

/// A module made of fixed parts, to stand where the real ones will.
final class SampleModule: NotchModule {
    let id: ModuleID
    var tab: ModuleTab?
    var badge: Int?
    var headerAccessory: AnyView?
    var homeCard: AnyView?
    var pill: ModulePill?

    init(
        _ id: ModuleID, tab: ModuleTab? = nil, badge: Int? = nil, headerAccessory: AnyView? = nil,
        homeCard: AnyView? = nil, pill: ModulePill? = nil
    ) {
        self.id = id
        self.tab = tab
        self.badge = badge
        self.headerAccessory = headerAccessory
        self.homeCard = homeCard
        self.pill = pill
    }
}
#endif
