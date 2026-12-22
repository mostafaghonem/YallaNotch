import NotchCore
import SwiftUI

/// The chosen day's date over the week strip, and beside them that day's events. Without access,
/// what it is for and the one thing to do.
struct CalendarTabView: View {
    let module: CalendarModule

    var body: some View {
        Group {
            switch module.access {
            case .notAsked:
                AccessPrompt(
                    message: module.text("access.ask"), action: module.text("access.allow"),
                    run: module.requestAccess
                )
                .disabled(module.isRequesting)
            case .denied:
                AccessPrompt(
                    message: module.text("access.denied"), action: module.text("access.openSettings"),
                    run: module.openPrivacySettings)
            case .granted:
                if let agenda = module.agenda {
                    AgendaView(module: module, agenda: agenda)
                } else {
                    // The events are on their way: saying there are none would be untrue.
                    Color.clear
                }
            }
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }
}

private struct AccessPrompt: View {
    let message: String
    let action: String
    let run: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(message)
                .font(Theme.Fonts.body)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .frame(maxWidth: 420)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: run) {
                Text(action)
                    .font(Theme.Fonts.emphasis)
                    .padding(.horizontal, 18)
                    .frame(height: 28)
            }
            .buttonStyle(.notch(.prominent))
        }
    }
}

private struct AgendaView: View {
    let module: CalendarModule
    let agenda: Agenda
    @Environment(\.theme) private var theme

    private static let stripWidth: CGFloat = 278

    var body: some View {
        let day = agenda.day(selected: module.selection, calendar: module.calendar)
        HStack(spacing: 14) {
            // Level with the list: the date beside the first row, the strip ending with the third.
            VStack(alignment: .leading, spacing: 12) {
                Text(day.start.formatted(module.format.weekday(.wide).day().month(.wide)))
                    .font(Theme.Fonts.title)
                    .lineLimit(1)
                    // Under the first day's name.
                    .padding(.horizontal, 6)
                    .accessibilityAddTraits(.isHeader)
                strip(selected: day)
            }
            .padding(.top, 8)
            .frame(width: Self.stripWidth)
            .frame(maxHeight: .infinity, alignment: .top)
            if day.items.isEmpty {
                Text(module.text(emptyKey(day)))
                    .font(Theme.Fonts.body)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity)
            } else {
                // Another day is another list, which opens at its own place.
                EventList(module: module, agenda: agenda, day: day)
                    .id(day.start)
            }
        }
    }

    /// Today comes first, so only the first day can have had events that are now over.
    private func emptyKey(_ day: AgendaDay) -> String {
        day.hadEvents ? "empty.done" : "empty.none"
    }

    private func strip(selected: AgendaDay) -> some View {
        HStack(spacing: 2) {
            ForEach(agenda.days, id: \.start) { day in
                dayButton(day, isSelected: day.start == selected.start)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(module.text("week.label"))
    }

    private func dayButton(_ day: AgendaDay, isSelected: Bool) -> some View {
        Button {
            module.selection = AgendaDay.selection(of: day.start, calendar: module.calendar)
        } label: {
            VStack(spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    Text(day.start.formatted(module.format.weekday(.abbreviated)))
                    Text(day.start.formatted(module.format.weekday(.narrow)))
                }
                .font(Theme.Fonts.detail)
                .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                Text(day.start.formatted(module.format.day()))
                    .font(isSelected ? Theme.Fonts.title : Theme.Fonts.body)
                    // The same for every day, so that the chosen one's larger number moves nothing.
                    .frame(height: 20)
                // A dot for a day with events: its presence says it, not its colour.
                Circle()
                    .fill(day.items.isEmpty ? .clear : theme.textPrimary)
                    .frame(width: 5, height: 5)
            }
            .lineLimit(1)
            .frame(width: 38, height: 72)
        }
        .buttonStyle(.notch(isSelected ? .selected : .plain))
        .accessibilityLabel(day.start.formatted(module.format.weekday(.wide).day().month(.wide).year()))
        // Not "no events" for a day whose events are over.
        .accessibilityValue(
            day.items.isEmpty && day.hadEvents
                ? module.text("empty.done") : module.text("week.events", day.items.count))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Rows of two lines. Three fit and half of a fourth shows, and arrows in the margin say which way
/// there is more.
private struct EventList: View {
    let module: CalendarModule
    let agenda: Agenda
    let day: AgendaDay
    @Environment(\.theme) private var theme
    @State private var more = More()

    private static let rowHeight: CGFloat = 36

    private struct More: Equatable {
        var above = false
        var below = false
    }

    var body: some View {
        HStack(spacing: 4) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(day.items) { item in
                            row(item).id(item.id)
                        }
                    }
                }
                .scrollIndicators(.never)
                .onScrollGeometryChange(for: More.self) { geometry in
                    More(
                        above: geometry.visibleRect.minY > 1,
                        below: geometry.visibleRect.maxY < geometry.contentSize.height - 1)
                } action: { _, new in
                    more = new
                }
                .onAppear {
                    if let focus = agenda.focus(in: day) { proxy.scrollTo(focus, anchor: .top) }
                }
            }
            VStack {
                arrow("chevron.up", isShown: more.above)
                Spacer()
                arrow("chevron.down", isShown: more.below)
            }
            .frame(width: 12)
            .padding(.vertical, 4)
            .accessibilityHidden(true)
        }
    }

    private func arrow(_ symbol: String, isShown: Bool) -> some View {
        Image(systemName: symbol)
            .font(Theme.Fonts.detail)
            .foregroundStyle(theme.textSecondary)
            .opacity(isShown ? 1 : 0)
    }

    private func spoken(_ time: String, state: String?) -> String {
        guard let state else { return time }
        return module.text("event.value", time, state)
    }

    /// The event under way is filled, heavier and says so in words.
    private func row(_ item: AgendaItem) -> some View {
        let isCurrent = item.id == agenda.currentID
        let state = isCurrent ? module.text("state.now") : item.id == agenda.nextID ? module.text("state.next") : nil
        return Button {
            module.openCalendar()
        } label: {
            HStack(spacing: 8) {
                CalendarMark(colour: item.event.colour)
                VStack(alignment: .leading, spacing: 1) {
                    Text(module.title(of: item.event))
                        .font(isCurrent ? Theme.Fonts.emphasis : Theme.Fonts.body)
                    Text(module.time(of: item))
                        .font(Theme.Fonts.detail)
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer(minLength: 0)
                if isCurrent, let state {
                    Text(state)
                        .font(Theme.Fonts.detailEmphasis)
                        .foregroundStyle(theme.accent)
                        .layoutPriority(1)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: Self.rowHeight)
            .background(
                isCurrent ? theme.card : .clear,
                in: RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.notch(.card))
        .accessibilityLabel(module.title(of: item.event))
        .accessibilityValue(spoken(module.time(of: item), state: state))
        .accessibilityHint(module.text("event.hint"))
    }
}
