import NotchCore
import SwiftUI

/// Under the input row while a day is picked: the two days asked for most, the month's arrows, and
/// the way back without choosing.
struct DayChoices: View {
    let module: TasksModule
    let month: TaskMonth
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                choice(module.todayDay)
                choice(module.todayDay.adding(days: 1))
                Spacer()
                Button(action: module.closeDayPicker) {
                    label(module.text("action.back"), symbol: "xmark")
                }
                .buttonStyle(.notch)
            }
            HStack(spacing: 4) {
                IconButton(symbol: "chevron.backward", label: module.text("day.previousMonth"), kind: .selected) {
                    module.showMonth(-1)
                }
                .disabled(month <= module.firstMonth)
                Text(module.monthName(month))
                    .font(Theme.Fonts.title)
                    .frame(width: 180)
                    .accessibilityAddTraits(.isHeader)
                IconButton(symbol: "chevron.forward", label: module.text("day.nextMonth"), kind: .selected) {
                    module.showMonth(1)
                }
            }
        }
        .padding(.top, 8)
        // VoiceOver's escape goes back too, before it would close the surface.
        .accessibilityAction(.escape, module.closeDayPicker)
    }

    private func choice(_ day: TaskDay) -> some View {
        let isChosen = module.shownDay == day
        return Button {
            module.pick(day)
        } label: {
            label(module.dayName(day), symbol: isChosen ? "checkmark" : nil)
                .background(isChosen ? theme.selection : theme.card, in: Capsule())
                .overlay(Ring(width: 1).fill(theme.cardStroke, style: FillStyle(eoFill: true)))
        }
        .buttonStyle(.notch)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func label(_ title: String, symbol: String?) -> some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).accessibilityHidden(true)
            }
            Text(title)
        }
        .font(Theme.Fonts.emphasis)
        .padding(.horizontal, 14)
        .frame(height: 28)
    }
}

/// A month of days to click. Today is ringed, the chosen day is filled, days with tasks have a dot.
struct MonthGrid: View {
    let module: TasksModule
    let month: TaskMonth
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale

    private static let cell = CGSize(width: 32, height: 24)
    /// Six rows of days and this fill the content's height.
    private static let headerHeight: CGFloat = 16

    var body: some View {
        let busy = module.busyDays
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, name in
                    Text(name)
                        .font(Theme.Fonts.detailEmphasis)
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: Self.cell.width, height: Self.headerHeight)
                }
            }
            .accessibilityHidden(true)
            ForEach(Array(month.weeks(firstWeekday: firstWeekday).enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(0..<week.count, id: \.self) { column in
                        if let day = week[column] {
                            dayButton(day, hasTasks: busy.contains(day))
                        } else {
                            Color.clear.frame(width: Self.cell.width, height: Self.cell.height)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(module.monthName(month))
        .accessibilityAction(.escape, module.closeDayPicker)
    }

    private func dayButton(_ day: TaskDay, hasTasks: Bool) -> some View {
        let isChosen = day == module.shownDay
        let isToday = day == module.todayDay
        return Button {
            module.pick(day)
        } label: {
            Text(module.dayNumber(day))
                .font((isChosen || isToday ? Theme.Fonts.detailEmphasis.weight(.bold) : Theme.Fonts.detail)
                    .monospacedDigit())
                .frame(width: Self.cell.width, height: Self.cell.height)
                // Under the number, inside the cell.
                .overlay(alignment: .bottom) {
                    if hasTasks {
                        Circle()
                            .fill(isChosen ? theme.onAccent : theme.tint(.pink))
                            .frame(width: 4, height: 4)
                            .padding(.bottom, 1)
                    }
                }
                .overlay {
                    if isToday {
                        // Filled between two outlines: a stroked capsule had spurs at its ends.
                        Ring(width: 1)
                            .fill(isChosen ? theme.onAccent : theme.textPrimary, style: FillStyle(eoFill: true))
                            .padding(isChosen ? 2 : 0.5)
                    }
                }
        }
        .buttonStyle(.notch(isChosen ? .prominent : .plain))
        .disabled(!TaskMonth.canChoose(day, today: module.todayDay, own: module.ownDay))
        .accessibilityLabel(module.fullDate(day))
        .accessibilityValue(module.context.l10n.joined(
            [isToday ? module.text("day.today") : nil, hasTasks ? module.text("day.hasTasks") : nil]
                .compactMap(\.self)))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var firstWeekday: Int {
        let week: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        return (week.firstIndex(of: locale.firstDayOfWeek) ?? 0) + 1
    }

    /// One or two letters each, starting on the locale's first day.
    private var weekdays: [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let names = calendar.veryShortStandaloneWeekdaySymbols
        let first = firstWeekday - 1
        return Array(names[first...] + names[..<first])
    }
}
