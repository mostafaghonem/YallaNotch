import NotchCore
import SwiftUI

/// One row for each running session, or why there is none.
struct SessionsTabView: View {
    let module: SessionsModule
    @Environment(\.theme) private var theme
    @State private var more = More()

    private struct More: Equatable {
        var above = false
        var below = false
    }

    var body: some View {
        Group {
            if !module.isLoaded {
                Color.clear
            } else if module.rows.isEmpty {
                empty
            } else {
                list
            }
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
        .background(PointerWatcher(changed: module.hold))
        .background(StopKeys(module: module))
    }

    @ViewBuilder
    private var empty: some View {
        if module.unreadable.isEmpty {
            EmptyState(symbol: "terminal", message: module.text("empty.title"), detail: module.text("empty.covers"))
        } else {
            EmptyState(
                symbol: "exclamationmark.triangle",
                message: module.unreadable.map(module.unreadableText).joined(separator: "\n"),
                // The advice is about the `claude` command, so not for Codex's log folder alone.
                detail: module.text(module.unreadable.contains(.claude) ? "unreadable.help" : "empty.covers"))
        }
    }

    /// The rows are of fixed heights, so how tall the list is follows from their number.
    private var scrolls: Bool {
        let notes = module.unreadable.count
        let rows = module.rows.count
        let height = CGFloat(notes) * Row.noteHeight + CGFloat(rows) * Row.height
            + CGFloat(max(0, notes + rows - 1)) * Row.spacing
        return height > Theme.Metrics.contentSize.height
    }

    private var list: some View {
        HStack(spacing: 4) {
            ScrollView {
                LazyVStack(spacing: Row.spacing) {
                    ForEach(module.unreadable, id: \.self) { tool in
                        Text(module.unreadableText(tool))
                            .font(Theme.Fonts.detail)
                            .foregroundStyle(theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .frame(height: Row.noteHeight)
                    }
                    ForEach(module.rows) { row in
                        ZStack {
                            if let question = module.board.stops.question, question.session.id == row.id {
                                StopQuestionView(module: module, session: row.session)
                            } else {
                                SessionRowView(module: module, row: row)
                            }
                        }
                        // Around both, so that it is not lost when one takes the other's place.
                        .background(HoverTracker(isHovered: Binding(
                            get: { module.hovered == row.id },
                            set: { module.hover(row.id, $0) })))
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
            // Only for a list that scrolls, so that the rows otherwise reach the inset.
            if scrolls {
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
    }

    private func arrow(_ symbol: String, isShown: Bool) -> some View {
        Image(systemName: symbol)
            .font(Theme.Fonts.detail)
            .foregroundStyle(theme.textSecondary)
            .opacity(isShown ? 1 : 0)
    }
}

private enum Row {
    /// Four rows fill the height, and the question takes the place of one without moving the rest.
    static let height: CGFloat = 37
    static let spacing: CGFloat = 4
    /// What says that a tool's sessions could not be read.
    static let noteHeight: CGFloat = 22
    static let textHeight: CGFloat = 31
    static let sideWidth: CGFloat = 220
    static let buttonSize: CGFloat = 24
    static let inset: CGFloat = 10
}

/// The title over what it is doing now, and at the side its state over its tool and folder. All
/// rows are one height. A column with one line has it in the middle. The stop button lies at the
/// trailing end, in a place that every row keeps free, so that nothing moves when it shows.
private struct SessionRowView: View {
    let module: SessionsModule
    let row: SessionRow
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @FocusState private var isButtonFocused: Bool

    private var isStoppable: Bool {
        row.session.stop != nil && !row.isGone && !module.board.stops.isStopping(row.id)
    }

    var body: some View {
        let session = row.session
        let title = session.title ?? module.text("title.untitled")
        let note = row.isGone ? nil : module.noteText(row.id)
        let step = note ?? (row.isGone ? nil : session.step.map(module.text(for:)))
        let state = module.stateText(row)
        let tool = module.text("tool.\(session.tool.rawValue)")

        let content = HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Theme.Fonts.emphasis)
                    // An ended row is quieter and says so; fading it would cost its contrast.
                    .foregroundStyle(session.title == nil || row.isGone ? theme.textSecondary : theme.textPrimary)
                    .modifier(OwnDirection(text: title))
                if let step {
                    Text(step)
                        .font(Theme.Fonts.detail)
                        .foregroundStyle(note == nil ? theme.textSecondary : theme.warning)
                        .modifier(OwnDirection(text: step))
                }
            }
            .frame(height: Row.textHeight)
            VStack(alignment: .trailing, spacing: 1) {
                if let state {
                    Text(state)
                        .font(Theme.Fonts.detailEmphasis)
                        .foregroundStyle(stateColour)
                }
                // Isolated: a folder's name can run the other way.
                Text(session.folder.map { module.text("row.where", tool, "\u{2068}\($0)\u{2069}") } ?? tool)
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(width: Row.sideWidth, height: Row.textHeight, alignment: .trailing)
        }
        .lineLimit(1)
        .padding(.leading, Row.inset)
        .padding(.trailing, Row.buttonSize + 2 * Row.inset)
        .frame(height: Row.height)
        .background(theme.card, in: RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))

        let spoken = module.context.l10n.joined([state, step, tool, session.folder].compactMap(\.self))

        ZStack(alignment: .trailing) {
            if module.apps[row.id] != nil {
                Button {
                    module.activate(session)
                } label: {
                    content
                }
                .buttonStyle(.notch(.card))
                .accessibilityLabel(title)
                .accessibilityValue(spoken)
                .accessibilityHint(module.text("row.hint"))
            } else {
                content
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    .accessibilityValue(spoken)
            }
            if isStoppable {
                IconButton(
                    symbol: "stop.circle", label: module.text("stop.button", "\u{2068}\(title)\u{2069}"),
                    size: Row.buttonSize
                ) {
                    module.ask(row.id)
                }
                .focused($isButtonFocused)
                .opacity(module.hovered == row.id || isButtonFocused || voiceOver ? 1 : 0)
                .padding(.trailing, Row.inset)
            }
        }
    }

    private var stateColour: Color {
        guard !row.isGone, !module.board.stops.isStopping(row.id) else { return theme.textSecondary }
        return switch row.session.state {
        case .working: theme.tint(.blue)
        case .waiting: theme.textPrimary
        case .idle, nil: theme.textSecondary
        }
    }
}

/// A row turned into "Stop it?". Keep is where Return goes, and lies at the trailing end, where
/// the stop button was: the second click of a double-click keeps the session.
private struct StopQuestionView: View {
    let module: SessionsModule
    /// The row as it is now.
    let session: AgentSession
    @Environment(\.theme) private var theme
    @AccessibilityFocusState private var isKeepSpoken: Bool

    var body: some View {
        let title = session.title ?? module.text("title.untitled")
        let question = module.text("stop.question", "\u{2068}\(title)\u{2069}")
        let consequence = module.consequenceText(session, isWorking: session.state == .working)

        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(question)
                    .font(Theme.Fonts.emphasis)
                    .foregroundStyle(theme.textPrimary)
                    // Cut in the middle, so that the question mark stays.
                    .truncationMode(.middle)
                Text(consequence)
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilitySortPriority(2)
            button(.stop, module.text("stop.confirm"), symbol: "stop.fill")
            button(.keep, module.text("stop.keep"))
                .accessibilityFocused($isKeepSpoken)
                .accessibilitySortPriority(1)
        }
        .padding(.horizontal, Row.inset)
        .frame(height: Row.height)
        .background(theme.card, in: RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
        .onAppear { isKeepSpoken = true }
    }

    private func button(_ answer: StopChoice, _ title: String, symbol: String? = nil) -> some View {
        Button {
            module.answer(answer)
        } label: {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
            .font(Theme.Fonts.emphasis)
            .foregroundStyle(answer == .stop ? theme.critical : theme.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: Row.buttonSize)
        }
        .buttonStyle(.notch(.control))
        .overlay {
            if module.choice == answer {
                Ring(width: 1.5).fill(theme.accent, style: FillStyle(eoFill: true)).allowsHitTesting(false)
            }
        }
        .fixedSize()
    }
}

/// What the keyboard talks to while a question is open. It is a `PanelKeyboardInput`, so that
/// Escape comes to it and takes the question back before it can close the panel.
private struct StopKeys: NSViewRepresentable {
    let module: SessionsModule

    func makeNSView(context: Context) -> StopKeyView {
        let view = StopKeyView()
        view.module = module
        module.keyView = view
        return view
    }

    func updateNSView(_ view: StopKeyView, context: Context) {
        module.keyView = view
    }
}

private final class StopKeyView: NSView, PanelKeyboardInput {
    weak var module: SessionsModule?

    /// Only under a question: otherwise the panel would count it as typing, and Escape would not close.
    override var acceptsFirstResponder: Bool { module?.board.stops.question != nil }
    override var needsPanelToBecomeKey: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, let panel = window as? NotchPanel {
            // Later, as this comes in the middle of a view update. Not if a field has taken over.
            Task {
                guard !panel.isEditing else { return }
                panel.releaseKeyboard()
            }
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func keyDown(with event: NSEvent) {
        guard let module, event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else {
            super.keyDown(with: event)
            return
        }
        // By key code, so that no layout changes them.
        switch event.keyCode {
        case 48, 123, 124: module.toggleChoice()
        // A held key answers nothing: it may be the one that opened the question.
        case 36, 49, 76:
            if !event.isARepeat { module.answer(module.choice) }
        case 53:
            if !event.isARepeat { module.answer(.keep, byEscape: true) }
        default: super.keyDown(with: event)
        }
    }
}

/// One line in the direction of its own text, cut at its end, on the row's leading side.
private struct OwnDirection: ViewModifier {
    let text: String

    func body(content: Content) -> some View {
        content
            .truncationMode(.tail)
            .environment(\.layoutDirection, TextDirection.of(text) == .rightToLeft ? .rightToLeft : .leftToRight)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Says whether the pointer is over the view. SwiftUI's `onHover` is not promised in a window that
/// is not key, so this asks AppKit for `activeAlways`.
private struct PointerWatcher: NSViewRepresentable {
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
            // The panel can open under a resting pointer, and then no entry is reported.
            guard let window, window.isVisible else { return }
            if bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) { changed?(true) }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func mouseEntered(with event: NSEvent) { changed?(true) }
        override func mouseExited(with event: NSEvent) { changed?(false) }
    }
}
