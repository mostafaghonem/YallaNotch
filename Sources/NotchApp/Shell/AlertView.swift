import NotchCore
import SwiftUI

/// An alert beside the camera: symbol and message in one wing, its value in the other. With no
/// camera the message runs on through the middle.
struct AlertView: View {
    let alert: NotchAlert
    let hasHardwareNotch: Bool
    let notchWidth: CGFloat
    let size: CGSize
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if hasHardwareNotch {
                ClosedWings(notchWidth: notchWidth, size: size) {
                    message
                } trailing: {
                    value.frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(spacing: 0) {
                    message
                    value
                }
                .padding(.horizontal, Theme.Metrics.surfaceTopRadius.closed)
                .frame(width: size.width, height: size.height)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var message: some View {
        HStack(spacing: 6) {
            Image(systemName: alert.symbol)
                .font(Theme.Fonts.icon)
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(theme.color(for: alert.tint))
                .accessibilityHidden(true)
            Text(alert.message)
                .font(Theme.Fonts.detailEmphasis)
                // Two lines must fit the height of the notch with air above and below.
                .lineHeight(.exact(points: 13.5))
                .foregroundStyle(theme.textPrimary)
                // Two lines of 11 pt need the height of a hardware notch.
                .lineLimit(size.height >= 30 ? 2 : 1)
                // Takes the second line rather than truncating the first.
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var value: some View {
        Text(alert.trailing ?? "")
            .font(Theme.Fonts.emphasis.monospacedDigit())
            .foregroundStyle(theme.color(for: alert.tint))
            .lineLimit(1)
            .padding(.horizontal, 6)
    }
}
