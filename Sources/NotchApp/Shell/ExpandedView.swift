import SwiftUI

/// The open surface: the header at notch height, then the selected tab.
struct ExpandedView: View {
    let host: ModuleHost
    /// Handed to the header only, which reads the alert: the tab below must not hear of it.
    let model: SurfaceModel
    let notchSize: CGSize
    let size: CGSize

    var body: some View {
        let tab = host.currentTab
        VStack(spacing: Theme.Metrics.contentTop) {
            HeaderRow(host: host, model: model, notchWidth: notchSize.width)
                .frame(width: Theme.Metrics.contentSize.width, height: notchSize.height)
            ZStack {
                if let module = host.modules.first(where: { $0.id == tab }) {
                    module.makeTabView()
                        .id(tab)
                        .transition(.opacity)
                }
            }
            .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
            .animation(.easeInOut(duration: 0.18), value: tab)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background { host.modules.first { $0.id == tab }?.dropSurface }
    }
}
