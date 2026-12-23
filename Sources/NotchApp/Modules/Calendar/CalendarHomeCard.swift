import NotchCore
import SwiftUI

/// How long until the event, or that it is on, and its title. The minutes move only while the card
/// is on screen.
struct CalendarHomeCard: View {
    let module: CalendarModule
    let event: CalendarEvent
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if module.ticks {
                TimelineView(.everyMinute) { card(at: $0.date) }
            } else {
                card(at: module.now)
            }
        }
        // Its title wraps, so beside other cards it needs no more than the least.
        .shrinksOnHome()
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
                        .foregroundStyle(event.start <= now ? theme.positive : theme.textPrimary)
                        .lineLimit(2)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        CalendarMark(colour: event.colour)
                        Text(title)
                            .font(Theme.Fonts.body)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .buttonStyle(.notch(.card))
        .accessibilityLabel(title)
        .accessibilityValue(when)
        .accessibilityHint(module.text("card.hint"))
    }
}
