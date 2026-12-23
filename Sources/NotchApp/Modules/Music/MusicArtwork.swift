import SwiftUI

/// The track's picture. Without one: a note, or nothing while one may still be coming.
struct MusicArtwork: View {
    /// The largest it is shown, at two pixels to the point.
    static let pixels = Int(tabSide) * 2
    static let tabSide: CGFloat = 136

    let music: MusicModule
    let side: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: (side * 0.1 + 3).rounded(), style: .continuous)
        ZStack {
            if let image = music.artwork {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                // Not the card's colour: on Home this lies on a card.
                shape.fill(theme.textSecondary.opacity(0.18))
                if !music.isAwaitingArtwork {
                    Image(systemName: "music.note")
                        .font(side > 60 ? Theme.Fonts.number : Theme.Fonts.icon)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.cardStroke, lineWidth: 1))
    }
}
