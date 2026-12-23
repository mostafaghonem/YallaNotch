import NotchCore
import SwiftUI

/// Today's tasks on Home: how many are done, and as many as fit, from the running one on. A tick
/// works here; everything else opens the tab.
struct TaskHomeCard: View {
    let module: TasksModule
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale

    private static let width: CGFloat = 236
    private static let minimumWidth: CGFloat = 170
    /// Under this inner width the times and the ring go, so that the titles and the heading keep
    /// their room.
    private static let roomyWidth: CGFloat = 180
    private static let headingHeight: CGFloat = 24
    /// Four of these and the heading fill the card.
    private static let rowHeight: CGFloat = 28
    private static let tickWidth: CGFloat = 24

    var body: some View {
        let list = module.homeList
        Card {
            GeometryReader { area in
                let isRoomy = area.size.width >= Self.roomyWidth
                VStack(spacing: 0) {
                    heading(list, isRoomy: isRoomy)
                        .frame(height: Self.headingHeight)
                    if list.total == 0 {
                        empty
                    } else {
                        ForEach(list.tasks) { task in
                            row(task, showsTimes: isRoomy)
                                .frame(height: Self.rowHeight)
                        }
                    }
                }
                .frame(width: area.size.width, height: area.size.height, alignment: .top)
            }
            // What the card asks for, however long its titles are.
            .frame(idealWidth: Self.width - 2 * Theme.Metrics.cardPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spokenTitle(list))
        .onAppear(perform: module.homeCardAppeared)
        .onDisappear(perform: module.homeCardDisappeared)
        .shrinksOnHome(to: Self.minimumWidth)
    }

    // MARK: - Heading

    private func heading(_ list: TaskPlan.HomeList, isRoomy: Bool) -> some View {
        HStack(spacing: 6) {
            Button(action: module.openFromHome) {
                HStack(spacing: 6) {
                    Image(systemName: "checklist")
                        .font(Theme.Fonts.icon)
                        .foregroundStyle(theme.tint(.pink))
                        .frame(width: Self.tickWidth)
                    Text(module.text("day.today"))
                        .font(Theme.Fonts.emphasis)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if list.total > 0 {
                        Text(module.context.l10n("card.fraction", table: "Tasks", number(list.done), number(list.total)))
                            .font(Theme.Fonts.detailEmphasis.monospacedDigit())
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize()
                        if isRoomy {
                            ring(Double(list.done) / Double(list.total))
                        }
                    }
                }
                .frame(height: Self.headingHeight)
            }
            .buttonStyle(.notch)
            .help(module.text("card.hint"))
            .accessibilityLabel(spokenTitle(list))
            .accessibilityHint(module.text("card.hint"))
            if list.hidden > 0 {
                let more = module.context.l10n("card.more", table: "Tasks", number(list.hidden))
                Button(action: module.openFromHome) {
                    Text(more)
                        .font(Theme.Fonts.detailEmphasis.monospacedDigit())
                        .padding(.horizontal, 6)
                        .frame(minWidth: Self.tickWidth)
                        .frame(height: Self.headingHeight)
                }
                .buttonStyle(.notch(.control))
                .fixedSize()
                .help(module.text("card.hint"))
                .accessibilityLabel(module.context.l10n("card.more.spoken", table: "Tasks", number(list.hidden)))
            }
        }
    }

    private func ring(_ done: Double) -> some View {
        ZStack {
            Circle().stroke(theme.selection, lineWidth: 3)
            Circle()
                .trim(from: 0, to: done)
                .stroke(theme.tint(.pink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 13, height: 13)
        .padding(.trailing, 2)
        .accessibilityHidden(true)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Text(module.text("list.empty"))
                .font(Theme.Fonts.body)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
            EmptyStateButton(title: module.text("card.add"), action: module.addFromHome)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Rows

    private func row(_ task: TaskItem, showsTimes: Bool) -> some View {
        let state = module.state(of: task)
        let isNow = state == .now
        let colour = isNow ? theme.positive : task.isDone ? theme.textSecondary : theme.textPrimary
        return HStack(spacing: 4) {
            Button {
                module.tickFromHome(task)
            } label: {
                // The running one has a dot in its ring, so that it is not told by colour alone.
                Image(systemName: task.isDone ? "checkmark.circle.fill" : isNow ? "circle.inset.filled" : "circle")
                    .font(Theme.Fonts.tab)
                    .foregroundStyle(isNow ? theme.positive : theme.textSecondary)
                    .frame(width: Self.tickWidth, height: Self.tickWidth)
            }
            .buttonStyle(.notch)
            Button(action: module.openFromHome) {
                HStack(spacing: 6) {
                    Text(task.title)
                        .font(isNow ? Theme.Fonts.emphasis : Theme.Fonts.body)
                        .foregroundStyle(colour)
                        .strikethrough(task.isDone)
                        .lineLimit(1)
                        .writingDirection(strategy: .contentBased)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showsTimes {
                        Text(times(task))
                            // Digits alone have no direction, and would put the end first in Arabic.
                            .writingDirection(strategy: .layoutBased)
                            .font(Theme.Fonts.detail.monospacedDigit())
                            .foregroundStyle(isNow ? theme.positive : theme.textSecondary)
                            .fixedSize()
                    }
                }
                .frame(height: Self.tickWidth)
            }
            .buttonStyle(.notch)
            // The card leaves AM and PM out, so the times are whole here.
            .help(module.context.l10n.joined([task.title, wholeTimes(task)]))
        }
        // One element to VoiceOver, which reads the task and ticks it.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(task.title)
        .accessibilityValue(spokenValue(task, isNow: isNow))
        .accessibilityAddTraits([.isButton, .isToggle])
        .accessibilityAction { module.tickFromHome(task) }
        .accessibilityAction(named: module.text("card.hint")) { module.openFromHome() }
    }

    /// Start and end without AM or PM: the list is one day in order, and the titles need the room.
    /// VoiceOver and the tab say them whole.
    private func times(_ task: TaskItem) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: .gmt)
            .hour(.defaultDigits(amPM: .omitted)).minute()
        style.calendar = Calendar(identifier: .gregorian)
        return module.context.l10n(
            "card.times", table: "Tasks", task.from.pickerDate.formatted(style), task.to.pickerDate.formatted(style))
    }

    private func wholeTimes(_ task: TaskItem) -> String {
        module.context.l10n("list.times", table: "Tasks", module.timeText(task.from), module.timeText(task.to))
    }

    private func spokenValue(_ task: TaskItem, isNow: Bool) -> String {
        module.context.l10n.joined([
            wholeTimes(task), isNow ? module.text("state.now") : nil,
            module.text(task.isDone ? "state.done" : "state.notDone"),
        ].compactMap(\.self))
    }

    private func spokenTitle(_ list: TaskPlan.HomeList) -> String {
        list.total == 0
            ? module.text("card.title")
            : module.context.l10n("card.count", table: "Tasks", number(list.done), number(list.total))
    }

    private func number(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }
}
