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
    }

    private var empty: some View {
        VStack(spacing: 6) {
            if module.unreadable.isEmpty {
                Text(module.text("empty.title"))
                    .font(Theme.Fonts.body)
            }
            ForEach(module.unreadable, id: \.self) { tool in
                Text(module.unreadableText(tool))
                    .font(Theme.Fonts.body)
            }
            // The advice is about the `claude` command, so not for Codex's log folder alone.
            Text(module.text(module.unreadable.contains(.claude) ? "unreadable.help" : "empty.covers"))
                .font(Theme.Fonts.detail)
                .foregroundStyle(theme.textSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        HStack(spacing: 4) {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(module.unreadable, id: \.self) { tool in
                        Text(module.unreadableText(tool))
                            .font(Theme.Fonts.detail)
                            .foregroundStyle(theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .frame(height: 22)
                    }
                    ForEach(module.rows) { row in
                        SessionRowView(module: module, row: row)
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
}

/// The title over what it is doing now, and at the side its state over its tool and folder. All
/// rows are one height and the title stays at the top, so a line that comes or goes moves nothing.
private struct SessionRowView: View {
    let module: SessionsModule
    let row: SessionRow
    @Environment(\.theme) private var theme

    /// Three rows show, and the edge of a fourth.
    private static let height: CGFloat = 39
    private static let textHeight: CGFloat = 31
    private static let sideWidth: CGFloat = 176

    var body: some View {
        let session = row.session
        let title = session.title ?? module.text("title.untitled")
        let step = row.isGone ? nil : session.step.map(module.text(for:))
        let state = module.stateText(row)
        let tool = module.text("tool.\(session.tool.rawValue)")

        let content = HStack(alignment: .firstTextBaseline, spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Theme.Fonts.emphasis)
                    // An ended row is quieter and says so; fading it would cost its contrast.
                    .foregroundStyle(session.title == nil || row.isGone ? theme.textSecondary : theme.textPrimary)
                    .modifier(OwnDirection(text: title))
                if let step {
                    Text(step)
                        .font(Theme.Fonts.detail)
                        .foregroundStyle(theme.textSecondary)
                        .modifier(OwnDirection(text: step))
                }
            }
            .frame(height: Self.textHeight, alignment: .top)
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
            .frame(width: Self.sideWidth, height: Self.textHeight, alignment: .topTrailing)
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: Self.height)
        .background(theme.card, in: RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))

        let spoken = module.context.l10n.joined([state, step, tool, session.folder].compactMap(\.self))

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
    }

    private var stateColour: Color {
        guard !row.isGone else { return theme.textSecondary }
        return switch row.session.state {
        case .working: theme.accent
        case .waiting: theme.textPrimary
        case .idle, nil: theme.textSecondary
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
