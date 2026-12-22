import SwiftUI

/// The clock on the surface and the cards beside it. The row never scrolls or squeezes: cards
/// that do not fit are left out, the last first.
struct HomeView: View {
    let features: [any NotchModule]
    let fixedDate: Date?

    var body: some View {
        let cards = features.compactMap { module in
            module.homeCard.map { HomeCard(id: module.id.rawValue, view: $0) }
        }
        ViewThatFits(in: .horizontal) {
            ForEach(cards.indices.reversed(), id: \.self) { last in
                row(cards[...last])
            }
            HomeClock(fixedDate: fixedDate, isAlone: true)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    private func row(_ cards: ArraySlice<HomeCard>) -> some View {
        HStack(spacing: Theme.Metrics.cardSpacing) {
            // Centred in what the cards leave free, so that one card leaves no hole.
            HomeClock(fixedDate: fixedDate, isAlone: false)
                .frame(maxWidth: .infinity)
            ForEach(cards) { card in
                ClampedWidth(range: Theme.Metrics.cardWidth) { card.view }
            }
        }
    }
}

private struct HomeCard: Identifiable {
    let id: String
    let view: AnyView
}

/// Gives its one view the width it asks for, held within `range`, and all the height there is.
private struct ClampedWidth: Layout {
    let range: ClosedRange<CGFloat>

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        let width = min(max(ideal.width, range.lowerBound), range.upperBound)
        return CGSize(width: width, height: proposal.height ?? ideal.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
