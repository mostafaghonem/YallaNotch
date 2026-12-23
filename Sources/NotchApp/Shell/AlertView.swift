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

    @ViewBuilder
    private var value: some View {
        if alert.trailingIsAction, let title = alert.trailing {
            action(title)
        } else {
            Text(alert.trailing ?? "")
                .font(Theme.Fonts.emphasis.monospacedDigit())
                .foregroundStyle(theme.color(for: alert.tint))
                .lineLimit(1)
                .padding(.horizontal, 6)
        }
    }

    /// Looks like the app's secondary button. It is not one: the whole alert takes the click.
    private func action(_ title: String) -> some View {
        Text(title)
            .font(Theme.Fonts.detailEmphasis)
            .foregroundStyle(theme.textPrimary)
            .lineLimit(1)
            .padding(.horizontal, 10)
            // Fits the 24 pt of an alert without a notch.
            .frame(height: 20)
            .background(theme.selection, in: Capsule())
            .overlay {
                if let ring = theme.selectionStroke {
                    Ring(width: 1.5).fill(ring, style: FillStyle(eoFill: true))
                }
            }
            .padding(.horizontal, 2)
    }
}
