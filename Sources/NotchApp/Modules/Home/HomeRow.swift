import NotchCore
import SwiftUI

extension View {
    /// Says that this card on Home can do with the narrowest width, and takes its own when there
    /// is room.
    func shrinksOnHome() -> some View {
        layoutValue(key: ShrinksOnHome.self, value: true)
    }
}

private nonisolated struct ShrinksOnHome: LayoutValueKey {
    static let defaultValue = false
}

/// The first view is the clock, centred in what the cards leave free, so that one card leaves no
/// hole. The others are cards, as tall as the row. Its own ideal width is the least it needs.
nonisolated struct HomeRow: Layout {
    let isCompact: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let needed = neededWidth(subviews, cardWidths(subviews))
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: max(needed, proposal.width ?? needed), height: proposal.height ?? ideal)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let clock = subviews.first else { return }
        let cards = cardWidths(subviews)
        let widths = HomeLayout.widths(cards, sharing: bounds.width - neededWidth(subviews, cards))
        let free = bounds.width - widths.reduce(0, +) - spacing(subviews)
        clock.place(
            at: CGPoint(x: bounds.minX + free / 2, y: bounds.midY), anchor: .center, proposal: .unspecified)
        var x = bounds.minX + free
        for (card, width) in zip(subviews.dropFirst(), widths) {
            x += Theme.Metrics.cardSpacing
            let size = ProposedViewSize(width: width, height: bounds.height)
            card.place(at: CGPoint(x: x, y: bounds.minY), proposal: size)
            x += width
        }
    }

    private func neededWidth(_ subviews: Subviews, _ cards: [HomeLayout.CardWidth]) -> Double {
        let clock = subviews.first?.sizeThatFits(.unspecified).width ?? 0
        return clock + cards.reduce(0) { $0 + $1.minimum } + spacing(subviews)
    }

    private func cardWidths(_ subviews: Subviews) -> [HomeLayout.CardWidth] {
        let range = Theme.Metrics.cardWidth
        let roomy = Double(range.lowerBound)...Double(range.upperBound)
        return subviews.dropFirst().map {
            HomeLayout.width(
                ideal: $0.sizeThatFits(.unspecified).width, shrinks: $0[ShrinksOnHome.self], roomy: roomy,
                isCompact: isCompact)
        }
    }

    private func spacing(_ subviews: Subviews) -> Double {
        Theme.Metrics.cardSpacing * Double(max(0, subviews.count - 1))
    }
}
