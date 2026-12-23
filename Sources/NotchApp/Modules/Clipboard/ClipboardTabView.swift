import NotchCore
import SwiftUI

/// Search and what can be done with all of it above one row of cards that scrolls sideways, or
/// what stands there when there is no such row.
struct ClipboardTabView: View {
    let module: ClipboardModule
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var layoutDirection

    private static let barHeight: CGFloat = 28
    private static let spacing: CGFloat = 6
    static let rowHeight = Theme.Metrics.contentSize.height - barHeight - spacing
    private static let searchWidth: CGFloat = 250

    var body: some View {
        content
            .padding(.horizontal, Theme.Metrics.contentInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ClipboardKeyArea(module: module))
    }

    @ViewBuilder
    private var content: some View {
        if !module.isOn {
            EmptyState(symbol: "doc.on.clipboard", message: text("off.message"), detail: text("off.detail")) {
                EmptyStateButton(title: text("turnOn")) { module.turnOn() }
            }
        } else if module.isAskingToTurnOff {
            EmptyState(symbol: "trash", message: text("ask.message"), detail: text("ask.detail")) {
                // In the order of the sessions' question, with the safe answer the marked one.
                HStack(spacing: 8) {
                    AnswerButton(
                        title: text("turnOff"), symbol: "power", isDestructive: true, isChosen: false,
                        height: Self.barHeight
                    ) {
                        module.confirmTurnOff()
                    }
                    .overlay { edge }
                    AnswerButton(title: text("ask.keep"), isChosen: true, height: Self.barHeight) { module.keepOn() }
                }
            }
        } else if module.isRefused {
            EmptyState(symbol: "hand.raised", message: text("refused.message"), detail: text("refused.detail")) {
                HStack(spacing: 8) {
                    EmptyStateButton(title: text("refused.open")) { module.openSystemSettings() }
                    quietButton("turnOff") { module.turnOff() }
                }
            }
        } else if module.history.entries.isEmpty {
            EmptyState(symbol: "doc.on.clipboard", message: text("empty"), detail: text("empty.detail")) {
                HStack(spacing: 8) {
                    if module.canUndo {
                        quietButton("undo", symbol: "arrow.uturn.backward") { module.undo() }
                    }
                    quietButton("turnOff", symbol: "power") { module.turnOff() }
                }
            }
        } else {
            VStack(spacing: Self.spacing) {
                bar.frame(height: Self.barHeight)
                row.frame(height: Self.rowHeight)
            }
        }
    }

    private func text(_ key: String) -> String {
        module.context.l10n(key, table: "Clipboard")
    }

    /// A button beside the main one, or in the bar.
    private func quietButton(_ key: String, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol).accessibilityHidden(true)
                }
                Text(text(key))
            }
            .font(Theme.Fonts.detailEmphasis)
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: Self.barHeight)
        }
        .buttonStyle(.notch(.control))
        .overlay { edge }
    }

    /// These lie on the surface, not on a card, and on white their fill alone does not show.
    private var edge: some View {
        Ring(width: 1).fill(theme.cardStroke, style: FillStyle(eoFill: true)).allowsHitTesting(false)
    }

    // MARK: - Bar

    private var bar: some View {
        HStack(spacing: 8) {
            searchField
                .frame(width: Self.searchWidth)
            Text(module.countText)
                .font(Theme.Fonts.detail)
                .foregroundStyle(theme.textSecondary)
                .monospacedDigit()
            Spacer(minLength: 8)
            if let notice = module.notice {
                Label {
                    Text(module.text(of: notice))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.warning)
                }
                .font(Theme.Fonts.detailEmphasis)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            }
            if module.canUndo {
                quietButton("undo", symbol: "arrow.uturn.backward") { module.undo() }
            }
            quietButton("clear", symbol: "xmark") { module.clear() }
                .disabled(module.history.entries.allSatisfy(\.isPinned))
                .help(text("clear.help"))
                .accessibilityHint(text("clear.help"))
            quietButton("turnOff", symbol: "power") { module.turnOff() }
        }
    }

    private var searchField: some View {
        @Bindable var module = module
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(Theme.Fonts.detail)
                .foregroundStyle(theme.textSecondary)
                .accessibilityHidden(true)
            PanelTextField(
                text: $module.search, placeholder: text("search"), layoutDirection: layoutDirection,
                colour: theme.textPrimary, placeholderColour: theme.textSecondary,
                submit: { module.focusFirst() }, cancel: {
                    module.search = ""
                    return true
                })
            if !module.search.isEmpty {
                IconButton(symbol: "xmark.circle.fill", label: text("search.clear"), size: 24) { module.search = "" }
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(height: Self.barHeight)
        .background(theme.control, in: Capsule())
        .overlay { edge }
    }

    // MARK: - Cards

    @ViewBuilder
    private var row: some View {
        let cards = module.cards
        if cards.isEmpty {
            EmptyState(symbol: "magnifyingglass", message: text("noResults"))
        } else {
            // Only while the tab shows, as the view is.
            TimelineView(.periodic(from: .now, by: 30)) { time in
                ScrollViewReader { scroll in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: Theme.Metrics.cardSpacing) {
                            ForEach(cards) { entry in
                                ClipboardCardView(module: module, entry: entry, now: module.fixedDate ?? time.date)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .fadesCutEnds()
                    .onChange(of: module.focused) { _, focused in
                        if let focused { scroll.scrollTo(focused) }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(text("list.label"))
        }
    }
}
