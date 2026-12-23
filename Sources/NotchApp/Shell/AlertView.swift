import AppKit
import NotchCore
import SwiftUI

/// An alert on one line beside the camera: symbol and message in one wing, its value in the other.
/// With no camera the two keep to the ends of the strip.
struct AlertView: View {
    let alert: NotchAlert
    let hasHardwareNotch: Bool
    let notchWidth: CGFloat
    let size: CGSize
    /// False when the widest strip is still too narrow, and the message takes two smaller lines.
    let fitsOneLine: Bool

    /// Inside the visible edge of the strip, and between a side and the camera.
    private static let inset: CGFloat = 10
    private static let clearance: CGFloat = 8

    var body: some View {
        Group {
            if hasHardwareNotch {
                ClosedWings(notchWidth: notchWidth, size: size) {
                    message
                        .padding(.leading, Self.inset)
                        .padding(.trailing, Self.clearance)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } trailing: {
                    value
                        .padding(.leading, Self.clearance)
                        .padding(.trailing, Self.inset)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(spacing: 2 * Self.clearance) {
                    message.frame(maxWidth: .infinity, alignment: .leading)
                    value
                }
                .padding(.horizontal, Theme.Metrics.surfaceTopRadius.closed + Self.inset)
                .frame(width: size.width, height: size.height)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var message: some View {
        // Two lines of 11 pt need the height of a hardware notch.
        AlertMessage(alert: alert, lines: fitsOneLine ? nil : size.height >= 30 ? 2 : 1)
    }

    private var value: some View {
        AlertValue(alert: alert)
    }

    /// The width each side needs on one line, measured from the very views that draw it.
    static func needs(of alert: NotchAlert, l10n: L10n) -> AlertNeeds {
        func width(_ side: some View) -> CGFloat {
            let view = side
                .fixedSize()
                .environment(\.locale, l10n.locale)
                .environment(\.layoutDirection, l10n.layoutDirection)
            return NSHostingView(rootView: view).fittingSize.width.rounded(.up)
        }
        let around = Theme.Metrics.surfaceTopRadius.closed + inset + clearance
        return AlertNeeds(
            leading: width(AlertMessage(alert: alert, lines: nil)) + around,
            trailing: width(AlertValue(alert: alert)) + around)
    }
}

/// The symbol and the message.
private struct AlertMessage: View {
    let alert: NotchAlert
    /// Nil: one line in the larger font. Else up to this many in the smaller one.
    let lines: Int?
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: alert.symbol)
                .font(Theme.Fonts.icon)
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(theme.color(for: alert.tint))
                .accessibilityHidden(true)
            text.foregroundStyle(theme.textPrimary)
        }
    }

    @ViewBuilder
    private var text: some View {
        if let lines {
            Text(alert.message)
                .font(Theme.Fonts.detailEmphasis)
                // Two lines must fit the height of the notch with air above and below.
                .lineHeight(.exact(points: 13.5))
                .lineLimit(lines)
                // Takes the second line rather than truncating the first.
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(alert.message)
                .font(Theme.Fonts.emphasis)
                .lineLimit(1)
        }
    }
}

/// What stands at the far end: a value, with a check mark when it reports something done, or the
/// action a click takes. Never truncated.
private struct AlertValue: View {
    let alert: NotchAlert
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            if alert.trailingIsAction, let title = alert.trailing {
                action(title)
            } else if let value = alert.trailing {
                Text(value)
                    .font(Theme.Fonts.emphasis.monospacedDigit())
                    .foregroundStyle(alert.trailingTint.map(theme.color) ?? theme.textSecondary)
                    .lineLimit(1)
            }
            if alert.marksDone {
                Image(systemName: "checkmark.circle")
                    .font(Theme.Fonts.icon)
                    .foregroundStyle(theme.tint(.blue))
                    .accessibilityHidden(true)
            }
        }
        .fixedSize()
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
    }
}
