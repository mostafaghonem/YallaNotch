import NotchCore
import SwiftUI

extension L10n {
    /// A whole percentage, 0 to 100, in the language's digits.
    func percent(_ value: Int) -> String {
        (Double(value) / 100).formatted(.percent.locale(locale))
    }
}

/// The battery in the header. It takes the header's font, and its colour until the charge is low,
/// when a mark joins the colour.
struct BatteryAccessory: View {
    let state: BatteryState
    let l10n: L10n
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            // The mark belongs to the battery, so it sits closer to it than the value does.
            HStack(spacing: 2) {
                Image(systemName: state.symbol)
                    .symbolRenderingMode(.monochrome)
                if state.severity != .normal {
                    Image(systemName: "exclamationmark")
                        .fontWeight(.bold)
                }
            }
            Text(l10n.percent(state.percent))
                .monospacedDigit()
        }
        .foregroundStyle(colour)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phrase)
    }

    private var colour: Color {
        switch state.severity {
        case .normal: theme.textSecondary
        case .low: theme.warning
        case .critical: theme.critical
        }
    }

    /// One sentence for VoiceOver.
    private var phrase: String {
        let key =
            switch (state.severity, state.activity) {
            case (.low, _): "status.low"
            case (.critical, _): "status.veryLow"
            case (.normal, .onBattery): "status.onBattery"
            case (.normal, .charging): "status.charging"
            case (.normal, .pluggedIn): "status.pluggedIn"
            case (.normal, .charged): "status.charged"
            }
        return l10n(key, table: "Battery", l10n.percent(state.percent))
    }
}
