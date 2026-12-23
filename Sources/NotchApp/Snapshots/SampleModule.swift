#if DEBUG
import NotchCore
import SwiftUI

/// A module made of fixed parts, to stand where the real ones will.
final class SampleModule: NotchModule {
    let id: ModuleID
    var tab: ModuleTab?
    var badge: Int?
    var pill: ModulePill?
    var homeNote: AnyView?
    var tabView: AnyView?

    func makeTabView() -> AnyView {
        tabView ?? AnyView(EmptyView())
    }

    init(
        _ id: ModuleID, tab: ModuleTab? = nil, badge: Int? = nil, pill: ModulePill? = nil, homeNote: String? = nil
    ) {
        self.id = id
        self.tab = tab
        self.badge = badge
        self.pill = pill
        self.homeNote = homeNote.map { AnyView(Text(verbatim: $0)) }
    }
}
#endif
