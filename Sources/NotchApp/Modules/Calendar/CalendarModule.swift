import NotchCore
import Observation
import SwiftUI

@Observable
final class CalendarModule: NotchModule {
    let id = ModuleID.calendar

    init(context: ModuleContext) {}
}

#if DEBUG
extension CalendarModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] { [] }
}
#endif
