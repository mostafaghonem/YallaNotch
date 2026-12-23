import NotchCore
import SwiftUI

/// The cup in the header while Don't Sleep is on, with the time left when it has an end. Its text
/// moves once a minute, and only while the header is on screen.
struct KeepAwakeSign: View {
    let module: QuickSettingsModule
    @Environment(\.theme) private var theme

    var body: some View {
        if let end = module.model.keepAwake.end {
            // Counted back from the end, so that the minute changes on time.
            TimelineView(.periodic(from: end.addingTimeInterval(-24 * 3600), by: 60)) { timeline in
                sign(left: module.length(max(0, end.timeIntervalSince(module.fixedDate ?? timeline.date))))
            }
        } else {
            sign(left: nil)
        }
    }

    private func sign(left: String?) -> some View {
        let phrase = left.map { module.text("header.left", $0) } ?? module.text("header.untilOff")
        return HStack(spacing: 4) {
            Image(systemName: QuickTile.keepAwake.symbol)
                .foregroundStyle(theme.accent)
            if let left {
                Text(left).monospacedDigit()
            }
        }
        .lineLimit(1)
        .fixedSize()
        .help(phrase)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phrase)
    }
}
