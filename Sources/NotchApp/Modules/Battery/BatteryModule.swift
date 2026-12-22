import NotchCore
import Observation
import SwiftUI

@Observable
final class BatteryModule: NotchModule {
    let id = ModuleID.battery

    init(context: ModuleContext) {}
}

#if DEBUG
extension BatteryModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] { [] }
}
#endif
