import SwiftUI

/// The one kind of container on the surface. Never put a card inside a card.
struct Card<Content: View>: View {
    @Environment(\.theme) private var theme
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        content
            .foregroundStyle(theme.textPrimary)
            .padding(Theme.Metrics.cardPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(theme.card, in: shape)
            .overlay(shape.strokeBorder(theme.cardStroke, lineWidth: 1))
    }
}
