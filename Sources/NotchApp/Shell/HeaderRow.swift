import SwiftUI

/// Beside the camera: what the modules put there on the leading side, settings on the trailing
/// side, and nothing behind the housing. An alert stands over its middle, drawn by `SurfaceView`;
/// the leading side gives way where the two would touch. The gear is always clear of it.
struct HeaderRow: View {
    let host: ModuleHost
    let model: SurfaceModel
    let notchWidth: CGFloat
    @Environment(\.theme) private var theme
    @State private var accessoriesWidth: CGFloat = 0

    private static let buttonSize: CGFloat = 26

    var body: some View {
        // In line with the content below, which is as wide as this row.
        let edge = Theme.Metrics.contentInset
        // The button's own padding brings the gear's glyph to that line.
        let buttonOverhang = (Self.buttonSize - 14) / 2
        let givesWay =
            model.alert != nil
            && model.layout.headerAccessoriesGiveWay(
                width: accessoriesWidth, inset: edge, alertWing: model.alertWing)
        HStack(spacing: 0) {
            HStack(spacing: Theme.Metrics.cardSpacing) {
                ForEach(accessories) { accessory in
                    accessory.view
                }
            }
            .font(Theme.Fonts.detailEmphasis)
            .foregroundStyle(theme.textSecondary)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { accessoriesWidth = $0 }
            // Hidden in place, so that nothing moves.
            .opacity(givesWay ? 0 : 1)
            .allowsHitTesting(!givesWay)
            .accessibilityHidden(givesWay)
            // With the alert only: the first measurement of the width must not fade.
            .animation(.easeOut(duration: 0.2), value: model.alert?.id)
            .padding(.leading, edge)
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: notchWidth)
            IconButton(
                symbol: "gearshape.fill", label: host.l10n("header.settings", table: "Shell"),
                size: Self.buttonSize, action: host.openSettings)
                .foregroundStyle(theme.textSecondary)
                .padding(.trailing, edge - buttonOverhang)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var accessories: [Accessory] {
        host.modules.compactMap { module in
            module.headerAccessory.map { Accessory(id: module.id.rawValue, view: $0) }
        }
    }

    private struct Accessory: Identifiable {
        let id: String
        let view: AnyView
    }
}
