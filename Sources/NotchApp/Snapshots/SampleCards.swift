#if DEBUG
import NotchCore
import SwiftUI

/// A card as a feature that does not exist yet might draw it, to judge how Home composes.
struct SampleEventCard: View {
    let title: String
    let time: String
    let countdown: String
    @Environment(\.theme) private var theme

    var body: some View {
        Button {} label: {
            Card {
                VStack(alignment: .leading, spacing: 2) {
                    Text(countdown).font(Theme.Fonts.title).foregroundStyle(theme.accent)
                    Spacer(minLength: 0)
                    Text(title).font(Theme.Fonts.emphasis).lineLimit(2)
                    Text(time).font(Theme.Fonts.detail).foregroundStyle(theme.textSecondary)
                }
                .frame(maxHeight: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.notch(.card))
    }
}
#endif
