#if DEBUG
import NotchCore
import SwiftUI

/// The alert only: no module is started, so no pasteboard is ever opened.
extension LinksModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        let alert = LinksModule(context: context).notchAlert(now: SnapshotScene.date)
        return [
            ("links-alert", SnapshotScene.closed(context: context, alert: alert)),
            ("links-alert-no-notch", SnapshotScene.closed(context: context, alert: alert, geometry: SnapshotScene.plain)),
        ]
    }
}
#endif
