import NotchCore
import SwiftUI

/// The items in one row that scrolls sideways, the AirDrop target at its trailing end.
struct TrayTabView: View {
    let module: TrayModule
    @Environment(\.theme) private var theme

    static let thumbnailSide: CGFloat = 72
    /// What the footer and the space around the two leave.
    private static let rowHeight = Theme.Metrics.contentSize.height - footerHeight - 8
    private static let footerHeight: CGFloat = 26

    var body: some View {
        HStack(spacing: Theme.Metrics.cardSpacing) {
            VStack(spacing: 4) {
                row
                    .frame(maxWidth: .infinity)
                    .frame(height: hasFooter ? Self.rowHeight : nil)
                if hasFooter {
                    footer
                        .frame(height: Self.footerHeight)
                }
            }
            airDrop
                .frame(width: 144)
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .padding(.vertical, 2)
        .background(TrayKeyArea(module: module))
    }

    private func text(_ key: String) -> String {
        module.context.l10n(key, table: "Tray")
    }

    /// An empty tray with nothing to say under it gives the whole height to what it shows. A drop
    /// target keeps the row's own.
    private var hasFooter: Bool {
        !module.store.items.isEmpty || module.store.canUndo || module.notice != nil || module.dragZone != nil
    }

    // MARK: - Row

    @ViewBuilder
    private var row: some View {
        if module.dragZone == .tray {
            target(symbol: "tray.and.arrow.down.fill", text: text("drop.keep"), colour: theme.accent)
        } else if module.dragZone == .full {
            target(symbol: "exclamationmark.triangle.fill", text: text("drop.full"), colour: theme.warning)
        } else if module.store.items.isEmpty {
            EmptyState(symbol: "tray.and.arrow.down", message: text("empty"))
        } else {
            ScrollViewReader { scroll in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 4) {
                        ForEach(module.store.items) { item in
                            TrayItemView(module: module, item: item)
                        }
                    }
                }
                .scrollIndicators(.never)
                // Only as far as brings it into view.
                .onChange(of: module.focusedItem) { _, focused in
                    if let focused { scroll.scrollTo(focused) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(text("list.label"))
        }
    }

    private func target(symbol: String, text: String, colour: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(Theme.Fonts.title)
                .accessibilityHidden(true)
            Text(text)
                .font(Theme.Fonts.emphasis)
                .lineLimit(2)
        }
        .foregroundStyle(colour)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colour.opacity(0.14), in: shape)
        .overlay { shape.strokeBorder(colour, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 4) {
            if let notice = module.notice {
                Label {
                    Text(noticeText(notice))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.warning)
                }
                .font(Theme.Fonts.detailEmphasis)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .padding(.leading, 4)
            }
            Spacer(minLength: 8)
            if module.store.canUndo {
                footerButton("footer.undo", symbol: "arrow.uturn.backward", kind: .selected) { module.undo() }
            }
            if !module.store.items.isEmpty {
                footerButton("footer.clear", symbol: "xmark", kind: .plain) { module.clearAll() }
                    .help(text("footer.clear.help"))
                    .accessibilityHint(text("footer.clear.help"))
            }
        }
    }

    private func footerButton(
        _ key: String, symbol: String, kind: NotchButtonStyle.Kind, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(text(key), systemImage: symbol)
                .font(Theme.Fonts.detailEmphasis)
                .padding(.horizontal, 10)
                .frame(height: 24)
        }
        .buttonStyle(.notch(kind))
        .foregroundStyle(kind == .plain ? theme.textSecondary : theme.textPrimary)
    }

    private func noticeText(_ notice: TrayNotice) -> String {
        switch notice {
        case .full: module.context.l10n("notice.full", table: "Tray", TrayStore.capacity)
        case .receiveFailed: text("notice.receiveFailed")
        case .airDropFailed: text("notice.airDropFailed")
        }
    }

    // MARK: - AirDrop

    @ViewBuilder
    private var airDrop: some View {
        let hasFiles = !module.store.presentItems.isEmpty
        // A container that stays, so that the marker behind it is one view for as long as the tab is.
        ZStack {
            if module.isAirDropAvailable && hasFiles && module.dragZone == nil {
                Button {
                    module.sendByAirDrop()
                } label: {
                    airDropCard(subtitle: text("airdrop.sendAll"))
                }
                .buttonStyle(.notch(.card))
                .help(text("airdrop.label"))
                .accessibilityLabel(text("airdrop.label"))
            } else {
                let subtitle = !module.isAirDropAvailable
                    ? text("airdrop.unavailable")
                    : text(module.dragZone == .airDrop ? "airdrop.release" : "airdrop.drop")
                airDropCard(subtitle: subtitle)
                    .help(module.isAirDropAvailable ? subtitle : text("airdrop.unavailable.help"))
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(module.isAirDropAvailable ? "" : text("airdrop.unavailable.help"))
            }
        }
        .background(TrayAirDropArea(module: module))
    }

    private func airDropCard(subtitle: String) -> some View {
        let isTarget = module.dragZone == .airDrop
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        return Card {
            VStack(spacing: 6) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(Theme.Fonts.title)
                    .foregroundStyle(module.isAirDropAvailable ? theme.accent : theme.textSecondary)
                    .accessibilityHidden(true)
                Text(text("airdrop.title"))
                    .font(Theme.Fonts.emphasis)
                    .foregroundStyle(module.isAirDropAvailable ? theme.textPrimary : theme.textSecondary)
                Text(subtitle)
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(isTarget ? theme.textPrimary : theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .overlay {
            if isTarget {
                shape.fill(theme.accent.opacity(0.18)).allowsHitTesting(false)
                shape.strokeBorder(theme.accent, lineWidth: 2)
            }
        }
    }
}
