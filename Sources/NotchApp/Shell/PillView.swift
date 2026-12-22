import SwiftUI

/// The live activity beside the camera: one item in each wing, nothing behind the housing.
struct PillView: View {
    let pill: ModulePill
    let notchWidth: CGFloat
    let size: CGSize
    @Environment(\.theme) private var theme

    var body: some View {
        ClosedWings(notchWidth: notchWidth, size: size) {
            pill.leading
        } trailing: {
            pill.trailing
        }
        .font(Theme.Fonts.pill)
        .foregroundStyle(theme.textPrimary)
        .lineLimit(1)
    }
}

/// The two sides of a closed surface. Each content is centred in what can be seen of its wing,
/// which is the wing less the curve at the screen's edge.
struct ClosedWings<Leading: View, Trailing: View>: View {
    let notchWidth: CGFloat
    let size: CGSize
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let curve = Theme.Metrics.surfaceTopRadius.closed
        let wing = max(0, (size.width - notchWidth) / 2 - curve)
        HStack(spacing: 0) {
            leading.frame(width: wing, height: size.height)
            Color.clear.frame(width: notchWidth, height: size.height)
            trailing.frame(width: wing, height: size.height)
        }
        .padding(.horizontal, curve)
    }
}
