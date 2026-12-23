import NotchCore
import SwiftUI

/// The row for writing a task, and under it today's tasks, tomorrow's and those left from earlier.
struct TasksTabView: View {
    let module: TasksModule
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection

    private static let inputHeight: CGFloat = 28
    /// Three rows fill the list, so that what is cut falls between rows.
    fileprivate static let rowHeight: CGFloat = 30
    private static let rowSpacing: CGFloat = 4
    /// With its spacing as high as a row, so that the list under it still cuts between rows.
    private static let noticeHeight: CGFloat = 28
    @State private var more = More()

    private struct More: Equatable {
        var above = false
        var below = false
    }

    var body: some View {
        VStack(spacing: 6) {
            inputRow
                .frame(height: Self.inputHeight)
            if let notice {
                noticeLine(notice)
                    .frame(height: Self.noticeHeight)
            }
            list
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    // MARK: - Input

    private var isEditing: Bool { module.draft.editing != nil }

    private var inputRow: some View {
        let field = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 8) {
            PanelTextField(
                text: Binding { module.title } set: { module.title = $0 },
                placeholder: module.text(isEditing ? "field.edit" : "field.new"),
                layoutDirection: layoutDirection, colour: theme.textPrimary,
                placeholderColour: theme.textSecondary, focusRequest: module.focusRequest,
                submit: module.save, cancel: module.resetDraft)
                .padding(.horizontal, 8)
                .frame(maxHeight: .infinity)
                .background(theme.card, in: field)
                .overlay(field.strokeBorder(isEditing ? theme.accent : theme.cardStroke, lineWidth: 1))
            timeField("time.from", Binding { module.from } set: { module.from = $0 })
            Text(verbatim: "–")
                .foregroundStyle(theme.textSecondary)
                .accessibilityHidden(true)
            timeField("time.to", Binding { module.to } set: { module.to = $0 })
            saveButton
            if isEditing {
                IconButton(
                    symbol: "xmark", label: module.text("action.cancel"), kind: .selected,
                    action: module.cancelEditing)
            }
            if module.store.canUndo {
                IconButton(
                    symbol: "arrow.uturn.backward", label: module.text("action.undo"), kind: .selected,
                    action: module.undo)
            }
        }
    }

    private func timeField(_ key: String, _ time: Binding<ClockTime>) -> some View {
        PanelTimeField(
            time: time, label: module.text(key), locale: locale, layoutDirection: layoutDirection,
            colour: theme.textPrimary, colorScheme: theme.colorScheme, submit: module.saveFromTimeField,
            cancel: module.resetDraft)
            .fixedSize()
    }

    private var saveButton: some View {
        Button(action: module.save) {
            Text(module.text(isEditing ? "action.save" : "action.add"))
                .font(Theme.Fonts.emphasis)
                .padding(.horizontal, 12)
                .frame(minWidth: 56, minHeight: 26)
        }
        // The accent only once there is something to do.
        .buttonStyle(.notch(module.canSave ? .prominent : .selected))
        .disabled(!module.canSave)
    }

    // MARK: - Notices

    private var notice: (text: String, isWarning: Bool)? {
        switch module.store.trouble {
        case .setAside: (module.text("notice.setAside"), true)
        case .unreadable: (module.text("notice.unreadable"), true)
        case .notSaved: (module.text("notice.notSaved"), true)
        case nil: module.savedForTomorrow ? (module.text("notice.tomorrow"), false) : nil
        }
    }

    private func noticeLine(_ notice: (text: String, isWarning: Bool)) -> some View {
        Label {
            Text(notice.text)
        } icon: {
            Image(systemName: notice.isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(notice.isWarning ? theme.warning : theme.textSecondary)
        }
        .font(Theme.Fonts.detailEmphasis)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - List

    @ViewBuilder
    private var list: some View {
        let today = module.today
        let tomorrow = module.tomorrow
        let earlier = module.earlier
        if today.isEmpty && tomorrow.isEmpty && earlier.isEmpty {
            Text(module.text("list.empty"))
                .font(Theme.Fonts.body)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scroll in
                HStack(spacing: 4) {
                    ScrollView {
                        VStack(spacing: Self.rowSpacing) {
                            ForEach(today) { task in
                                TaskRow(module: module, task: task, isEarlier: false)
                            }
                            group("list.tomorrow", tomorrow, isEarlier: false)
                            group("list.earlier", earlier, isEarlier: true)
                        }
                        .scrollTargetLayout()
                    }
                    // Comes to rest on a row, never through the letters of one.
                    .scrollTargetBehavior(.viewAligned)
                    .scrollIndicators(.never)
                    .onScrollGeometryChange(for: More.self) { geometry in
                        More(
                            above: geometry.visibleRect.minY > 1,
                            below: geometry.visibleRect.maxY < geometry.contentSize.height - 1)
                    } action: { _, new in
                        more = new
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
                // Opens on what is not over yet.
                .onAppear {
                    let first = today.first { [.now, .upcoming].contains(module.state(of: $0)) }
                    if let first { scroll.scrollTo(first.id, anchor: .top) }
                    #if DEBUG
                    if let top = module.previewTop { scroll.scrollTo(top, anchor: .top) }
                    #endif
                }
                .onChange(of: module.lastSaved) { _, saved in
                    if let saved { scroll.scrollTo(saved) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(module.text("list.label"))
            }
        }
    }

    /// A header as high as a row, and its tasks. Nothing when there are none.
    @ViewBuilder
    private func group(_ key: String, _ tasks: [TaskItem], isEarlier: Bool) -> some View {
        if !tasks.isEmpty {
            Text(module.text(key))
                .font(Theme.Fonts.detailEmphasis)
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: Self.rowHeight)
                .accessibilityAddTraits(.isHeader)
            ForEach(tasks) { task in
                TaskRow(module: module, task: task, isEarlier: isEarlier)
            }
        }
    }

    private func arrow(_ symbol: String, isShown: Bool) -> some View {
        Image(systemName: symbol)
            .font(Theme.Fonts.detail)
            .foregroundStyle(theme.textSecondary)
            .opacity(isShown ? 1 : 0)
    }
}

/// Tick, title, when, and on hover the two actions.
private struct TaskRow: View {
    let module: TasksModule
    let task: TaskItem
    let isEarlier: Bool
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale

    private static let button: CGFloat = 24

    var body: some View {
        let state = module.state(of: task)
        let isHovered = module.hoveredTask == task.id
        let isBeingEdited = module.draft.editing == task.id
        HStack(spacing: 6) {
            tick(state)
            Button {
                module.edit(task)
            } label: {
                label(state)
            }
            .buttonStyle(.notch)
            .help(task.title)
            .accessibilityLabel(task.title)
            .accessibilityValue(spokenValue(state))
            .accessibilityHint(module.text("action.edit"))
            .accessibilityAction(named: module.text("action.delete")) { module.delete(task) }
            HStack(spacing: 2) {
                IconButton(symbol: "pencil", label: module.text("action.edit"), size: Self.button) {
                    module.edit(task)
                }
                IconButton(symbol: "trash", label: module.text("action.delete"), size: Self.button) {
                    module.delete(task)
                }
            }
            .foregroundStyle(theme.textSecondary)
            .opacity(isHovered ? 1 : 0)
            // A row can come to rest under a still pointer, and what cannot be seen takes no click.
            .allowsHitTesting(isHovered)
            // VoiceOver has both on the title: pressing edits, and there is a delete action.
            .accessibilityHidden(true)
        }
        .frame(height: TasksTabView.rowHeight)
        .background(
            isBeingEdited ? theme.selection : .clear,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .background(RowHover { module.hover(task.id, $0) })
        .id(task.id)
    }

    private func tick(_ state: TaskState) -> some View {
        Button {
            module.toggleDone(task)
        } label: {
            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                .font(Theme.Fonts.tab)
                .foregroundStyle(state == .now ? theme.positive : theme.textSecondary)
                .frame(width: Self.button, height: Self.button)
        }
        .buttonStyle(.notch)
        .accessibilityLabel(task.title)
        .accessibilityValue(module.text(task.isDone ? "state.done" : "state.notDone"))
        .accessibilityAddTraits(.isToggle)
    }

    private func label(_ state: TaskState) -> some View {
        HStack(spacing: 8) {
            Text(task.title)
                .font(state == .now ? Theme.Fonts.emphasis : Theme.Fonts.body)
                .foregroundStyle(titleColour(state))
                .strikethrough(task.isDone)
                .lineLimit(1)
                // Each title runs its own way, and stays at the row's leading side.
                .writingDirection(strategy: .contentBased)
                .frame(maxWidth: .infinity, alignment: .leading)
            if state == .now {
                Text(module.text("state.now"))
                    .font(Theme.Fonts.emphasis)
                    .foregroundStyle(theme.positive)
                    .fixedSize()
            }
            Text(when)
                // Digits alone have no direction, and would put the end before the start in Arabic.
                .writingDirection(strategy: .layoutBased)
                .font(Theme.Fonts.detail.monospacedDigit())
                .foregroundStyle(state == .now ? theme.positive : theme.textSecondary)
                .fixedSize()
        }
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity)
    }

    private func titleColour(_ state: TaskState) -> Color {
        switch state {
        case .now: theme.positive
        case .done: theme.textSecondary
        case .upcoming, .over: theme.textPrimary
        }
    }

    private var when: String {
        let times = module.context.l10n(
            "list.times", table: "Tasks", module.timeText(task.from), module.timeText(task.to))
        guard isEarlier else { return times }
        // The day as written on the task, on a fixed calendar.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let day = calendar.date(from: DateComponents(year: task.day.year, month: task.day.month, day: task.day.day))
        guard let day else { return times }
        let format = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).day().month(.abbreviated)
        return "\(day.formatted(format))  \(times)"
    }

    private func spokenValue(_ state: TaskState) -> String {
        module.context.l10n.joined(
            [state == .now ? module.text("state.now") : nil, task.isDone ? module.text("state.done") : nil, when]
                .compactMap(\.self))
    }
}

/// Says when the pointer is over a row. SwiftUI's `onHover` is not promised in a window that is
/// not key, so this asks AppKit for `activeAlways`.
private struct RowHover: NSViewRepresentable {
    let changed: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        TrackingView()
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.changed = changed
    }

    final class TrackingView: NSView {
        var changed: ((Bool) -> Void)?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        /// Behind the row, and never in the way of a click.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func mouseEntered(with event: NSEvent) { changed?(true) }
        override func mouseExited(with event: NSEvent) { changed?(false) }
    }
}
