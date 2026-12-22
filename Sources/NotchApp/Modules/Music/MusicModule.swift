import NotchCore
import Observation
import SwiftUI

@Observable
final class MusicModule: NotchModule {
    let id = ModuleID.music

    init(context: ModuleContext) {}
}

#if DEBUG
extension MusicModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] { [] }
}
#endif
