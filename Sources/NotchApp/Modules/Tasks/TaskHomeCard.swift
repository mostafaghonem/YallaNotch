import NotchCore
import SwiftUI

/// The running task, or the one that starts within the hour.
struct TaskHomeCard: View {
    let module: TasksModule
    let task: TaskItem
    @Environment(\.theme) private var theme

    var body: some View {
        let isNow = module.state(of: task) == .now
        let headline = isNow
            ? module.text("state.now")
            : module.context.l10n("card.startsAt", table: "Tasks", module.timeText(task.from))
        let until = module.context.l10n("card.until", table: "Tasks", module.timeText(task.to))
        Button {
            module.context.openTab(.tasks)
        } label: {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text(headline)
                        .font(Theme.Fonts.title)
                        .foregroundStyle(isNow ? theme.positive : theme.textPrimary)
                        .lineLimit(1)
                    Text(task.title)
                        .font(Theme.Fonts.body)
                        .lineLimit(2)
                        .writingDirection(strategy: .contentBased)
                    if isNow {
                        Text(until)
                            .font(Theme.Fonts.detail)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .buttonStyle(.notch(.card))
        .accessibilityLabel(task.title)
        .accessibilityValue(isNow ? module.context.l10n.joined([headline, until]) : headline)
        .accessibilityHint(module.text("card.hint"))
        // Its title wraps, so beside other cards it needs no more than the least.
        .shrinksOnHome()
    }
}
