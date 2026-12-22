import NotchCore
import Observation
import SwiftUI

@Observable
final class TimerModule: NotchModule {
    let id = ModuleID.timer

    init(context: ModuleContext) {}
}

#if DEBUG
extension TimerModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] { [] }
}
#endif
