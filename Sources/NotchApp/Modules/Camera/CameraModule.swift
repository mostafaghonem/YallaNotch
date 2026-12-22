import NotchCore
import Observation
import SwiftUI

@Observable
final class CameraModule: NotchModule {
    let id = ModuleID.camera

    init(context: ModuleContext) {}
}

#if DEBUG
extension CameraModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] { [] }
}
#endif
