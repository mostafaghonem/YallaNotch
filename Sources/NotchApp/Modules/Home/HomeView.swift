import NotchCore
import SwiftUI

/// The clock on the surface and the cards beside it. The row never scrolls or squeezes. When the
/// cards do not fit, the date is shortened and they are narrowed, and only then is one left out,
/// the last first.
struct HomeView: View {
    let features: [any NotchModule]
    let fixedDate: Date?

    var body: some View {
        let cards = features.compactMap { module in
            module.homeCard.map { HomeCard(id: module.id.rawValue, view: $0) }
        }
        ViewThatFits(in: .horizontal) {
            ForEach(HomeLayout.attempts(cards: cards.count), id: \.self) { attempt in
                row(cards.prefix(attempt.cards), isCompact: attempt.isCompact)
            }
            HomeClock(fixedDate: fixedDate, isAlone: true)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    private func row(_ cards: ArraySlice<HomeCard>, isCompact: Bool) -> some View {
        HomeRow(isCompact: isCompact) {
            HomeClock(fixedDate: fixedDate, isAlone: false, isCompact: isCompact)
            ForEach(cards) { card in
                card.view
            }
        }
    }
}

private struct HomeCard: Identifiable {
    let id: String
    let view: AnyView
}
