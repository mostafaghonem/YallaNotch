import NotchCore
import SwiftUI

/// The clock on the surface and the cards beside it. The row never scrolls or squeezes. When the
/// cards do not fit, the date is shortened and they are narrowed, and only then is one left out,
/// the last first. A hidden tab's card is not here at all.
struct HomeView: View {
    let features: [any NotchModule]
    let settings: AppSettings
    let fixedDate: Date?

    var body: some View {
        let shown = features.filter { settings.isShown($0.id) }
        let cards = HomeLayout.order(shown.map(\.id)).compactMap { id in
            shown.first { $0.id == id }?.homeCard.map { HomeCard(id: id, view: $0) }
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
    let id: ModuleID
    let view: AnyView
}
