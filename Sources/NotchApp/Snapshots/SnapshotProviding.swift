#if DEBUG
import SwiftUI

/// What a module shows `--snapshots`. `context` carries the theme and language being rendered;
/// build each view with `SnapshotScene`, from fixture data only.
protocol SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)]
}
#endif
