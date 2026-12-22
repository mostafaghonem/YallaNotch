import NotchCore
import SwiftUI

/// Placeholder content. It fills the panel; the surface hangs from the top centre,
/// exactly on `SurfaceLayout.surfaceFrame(for:)`.
struct SurfaceView: View {
    let model: SurfaceModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = model.state
        ZStack(alignment: .top) {
            surface(state)
                // Under Reduce Motion each state is a new view, so it cross-fades instead of morphing.
                .id(reduceMotion ? state : .idle)
                .transition(.opacity)
            if state == .expanded {
                tabBar.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(animation(to: state), value: state)
    }

    private func animation(to state: SurfaceState) -> Animation {
        if reduceMotion { return .easeInOut(duration: 0.2) }
        return state == .expanded
            ? .spring(response: 0.38, dampingFraction: 0.82)
            : .spring(response: 0.32, dampingFraction: 0.95)
    }

    private func surface(_ state: SurfaceState) -> some View {
        let size = model.layout.surfaceSize(for: state)
        let shape = NotchShape(
            topRadius: state == .expanded ? 14 : 8,
            bottomRadius: state == .expanded ? 28 : 12)
        return shape
            .fill(.black)
            .overlay { content(state).padding(.horizontal, 20) }
            .clipShape(shape)
            .frame(width: size.width, height: size.height)
    }

    /// The middle of the closed surface is behind the camera housing, so content stays at the sides.
    @ViewBuilder
    private func content(_ state: SurfaceState) -> some View {
        switch state {
        case .idle:
            EmptyView()
        case .pill:
            HStack {
                Image(systemName: "timer")
                Spacer()
                Image(systemName: "ellipsis")
            }
            .font(.caption)
            .foregroundStyle(.white)
            .accessibilityHidden(true)
        case .alert:
            if let alert = model.alert {
                HStack {
                    Label(alert.message, systemImage: alert.symbol)
                    Spacer()
                    if let trailing = alert.trailing { Text(trailing) }
                }
                .font(.caption)
                .lineLimit(1)
                .foregroundStyle(.white)
            }
        case .expanded:
            Image(systemName: "rectangle.dashed")
                .font(.largeTitle)
                .foregroundStyle(.white)
                .accessibilityHidden(true)
        }
    }

    /// Drawn so that the tab bar's part of the hit region is never invisible.
    private var tabBar: some View {
        let layout = model.layout
        let frame = layout.tabBarFrame
        return Capsule()
            .fill(.black)
            .frame(width: frame.width, height: frame.height)
            .padding(.top, layout.surfaceFrame(for: .expanded).maxY - frame.maxY)
    }
}
