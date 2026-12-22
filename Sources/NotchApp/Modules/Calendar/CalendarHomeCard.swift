import NotchCore
import SwiftUI

/// How long until the event, or that it is on, and its title. The minutes move only while the card
/// is on screen.
struct CalendarHomeCard: View {
    let module: CalendarModule
    let event: CalendarEvent
    @Environment(\.theme) private var theme

    /// With the padding, the narrowest a card may be: any wider and Home has no room for it beside
    /// the music and timer cards. Fixed, so that a long title wraps and asks for no more.
    private static let width: CGFloat = 96

    var body: some View {
        if module.ticks {
            TimelineView(.everyMinute) { card(at: $0.date) }
        } else {
            card(at: module.now)
        }
    }

    private func card(at now: Date) -> some View {
        let when = module.wait(until: event.start, from: now)
        let title = module.title(of: event)
        return Button {
            module.context.openTab(.calendar)
        } label: {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text(when)
                        .font(Theme.Fonts.title)
                        .foregroundStyle(event.start <= now ? theme.accent : theme.textPrimary)
                        .lineLimit(2)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        CalendarMark(colour: event.colour)
                        Text(title)
                            .font(Theme.Fonts.body)
                            .lineLimit(2)
                    }
                }
                .frame(idealWidth: Self.width, maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.notch(.card))
        .accessibilityLabel(title)
        .accessibilityValue(when)
        .accessibilityHint(module.text("card.hint"))
    }
}
