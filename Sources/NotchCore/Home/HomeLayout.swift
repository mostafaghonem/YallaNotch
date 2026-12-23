import Foundation

/// How Home fits its cards beside the clock.
public enum HomeLayout {
    public struct Attempt: Hashable, Sendable {
        /// How many cards, from the first.
        public let cards: Int
        /// A short date under the clock and narrower cards.
        public let isCompact: Bool
    }

    public struct CardWidth: Equatable, Sendable {
        /// What it cannot do without.
        public let minimum: Double
        /// What it takes when there is room.
        public let preferred: Double

        public init(minimum: Double, preferred: Double) {
            self.minimum = minimum
            self.preferred = preferred
        }

        fileprivate var lack: Double { preferred - minimum }
    }

    private static let compactMaximum = 160.0
    private static let cardOrder: [ModuleID] = [.prayer, .tasks, .music, .timer, .calendar]

    /// The order of the cards, which is not that of the tabs, so that what matters most is left
    /// out last. A card not named here follows, in the order given.
    public static func order(_ ids: [ModuleID]) -> [ModuleID] {
        cardOrder.filter(ids.contains) + ids.filter { !cardOrder.contains($0) }
    }

    /// In the order to try them: a card is left out only when the compact layout has no room either.
    public static func attempts(cards count: Int) -> [Attempt] {
        (0..<count).reversed().flatMap { last in
            [Attempt(cards: last + 1, isCompact: false), Attempt(cards: last + 1, isCompact: true)]
        }
    }

    /// `ideal` is what the card asks for, and `roomy` the widths a card may have when there is room.
    /// A compact row promises a card less, and one that `shrinks` can always do with the minimum.
    public static func width(
        ideal: Double, shrinks: Bool, roomy: ClosedRange<Double>, isCompact: Bool
    ) -> CardWidth {
        let preferred = min(max(ideal, roomy.lowerBound), roomy.upperBound)
        let promised = isCompact ? min(preferred, max(compactMaximum, roomy.lowerBound)) : preferred
        return CardWidth(minimum: shrinks ? roomy.lowerBound : promised, preferred: preferred)
    }

    /// Each card's width when `spare` is left over after every minimum. It goes first to the card
    /// that lacks least, so that as many as possible are whole.
    public static func widths(_ cards: [CardWidth], sharing spare: Double) -> [Double] {
        var left = max(0, spare)
        var widths = cards.map(\.minimum)
        for index in cards.indices.sorted(by: { cards[$0].lack < cards[$1].lack }) {
            let extra = min(left, cards[index].lack)
            widths[index] += extra
            left -= extra
        }
        return widths
    }
}
