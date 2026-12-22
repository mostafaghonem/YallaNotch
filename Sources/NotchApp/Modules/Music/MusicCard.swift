import SwiftUI

extension Theme.Metrics {
    /// The height of the control row of a card on Home, so that neighbouring rows line up.
    static let cardControlHeight: CGFloat = 30
}

/// The card on Home. A click on it opens the tab; the controls are beside that button, not in it.
struct MusicCard: View {
    let music: MusicModule
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: music.openTab) {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        MusicArtwork(music: music, side: 52)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(music.track?.title ?? "")
                                .font(Theme.Fonts.emphasis)
                            Text(music.track?.artist ?? "")
                                .font(Theme.Fonts.detail)
                                .foregroundStyle(theme.textSecondary)
                        }
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    // Room for the controls, which lie over the card.
                    Color.clear.frame(height: Theme.Metrics.cardControlHeight)
                }
            }
        }
        .buttonStyle(.notch(.card))
        .accessibilityHint(music.l10n("card.open", table: "Music"))
        // The track is read before the controls that lie over it.
        .accessibilitySortPriority(1)
        .overlay(alignment: .bottom) {
            MusicControls(music: music, isOnCard: true)
                .frame(height: Theme.Metrics.cardControlHeight)
                .padding(.bottom, Theme.Metrics.cardPadding)
        }
        .accessibilityElement(children: .contain)
    }
}
