import NotchCore
import Observation
import SwiftUI

@Observable
final class TrayModule: NotchModule {
    let id = ModuleID.tray

    init(context: ModuleContext) {}
}

#if DEBUG
extension TrayModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] { [] }
}
#endif
