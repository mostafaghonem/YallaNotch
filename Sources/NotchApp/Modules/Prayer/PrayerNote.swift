import NotchCore
import SwiftUI

/// The next prayer and its countdown, under the clock on Home. The clock gives the font and colour.
struct PrayerNote: View {
    let module: PrayerModule

    var body: some View {
        if let next = module.status.next {
            PrayerTicker(module: module, target: next.date) { countdown in
                HStack(spacing: 4) {
                    // Cut short before the countdown is.
                    Text(module.text("countdown.title", module.name(next.prayer)))
                    Text(module.words(countdown))
                        .monospacedDigit()
                        .fixedSize()
                        .layoutPriority(1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    module.text("countdown.spoken", module.name(next.prayer), module.spoken(countdown)))
            }
        } else {
            Text(module.text("note.none"))
        }
    }
}
