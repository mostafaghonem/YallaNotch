import NotchCore
import SwiftUI

/// An alert beside the camera: symbol and message in one wing, its value in the other.
struct AlertView: View {
    let alert: NotchAlert
    let notchWidth: CGFloat
    let size: CGSize
    @Environment(\.theme) private var theme

    var body: some View {
        let tint = theme.color(for: alert.tint)
        ClosedWings(notchWidth: notchWidth, size: size) {
            HStack(spacing: 6) {
                Image(systemName: alert.symbol)
                    .font(Theme.Fonts.icon)
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(tint)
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
        } trailing: {
            Text(alert.trailing ?? "")
                .font(Theme.Fonts.emphasis.monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
