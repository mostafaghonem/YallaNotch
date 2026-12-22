import NotchCore
import SwiftUI

/// The tabs below the surface. The selected one is filled and heavier, not only coloured.
struct TabBar: View {
    let host: ModuleHost
    @Environment(\.theme) private var theme

    var body: some View {
        let selected = host.currentTab
        HStack(spacing: 2) {
            ForEach(items) { item in
                button(item, isSelected: item.id == selected)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(host.l10n("tabs.label", table: "Shell"))
    }

    private func button(_ item: Item, isSelected: Bool) -> some View {
        let title = host.l10n(item.tab.titleKey, table: item.tab.table)
        return Button {
            host.select(item.id)
        } label: {
            Image(systemName: item.tab.symbol)
                .symbolVariant(isSelected ? .fill : .none)
                .font(.system(size: 14, weight: isSelected ? .bold : .regular))
                .foregroundStyle(isSelected ? theme.accent : theme.textSecondary)
                .frame(width: 50, height: 28)
                .overlay(alignment: .topTrailing) { badge(item.badge) }
        }
        .buttonStyle(.notch(isSelected ? .selected : .plain))
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(item.badge.map { $0.formatted(.number.locale(host.l10n.locale)) } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func badge(_ count: Int?) -> some View {
        if let count {
            Text(count, format: .number)
                .font(Theme.Fonts.detailEmphasis.monospacedDigit())
                .foregroundStyle(theme.surface)
                .padding(.horizontal, 4)
                .frame(minWidth: 15, minHeight: 15)
                .background(theme.accent, in: Capsule())
                .offset(x: -3, y: -2)
        }
    }

    private var items: [Item] {
        host.modules.compactMap { module in
            module.tab.map { Item(id: module.id, tab: $0, badge: module.badge.flatMap { $0 > 0 ? $0 : nil }) }
        }
    }

    private struct Item: Identifiable {
        let id: ModuleID
        let tab: ModuleTab
        let badge: Int?
    }
}
