import NotchCore
import SwiftUI

/// The tabs below the surface. The selected one is filled and heavier, not only coloured.
struct TabBar: View {
    let host: ModuleHost
    let hovered: (ModuleID, Bool) -> Void
    let focused: (ModuleID?) -> Void
    @Environment(\.theme) private var theme
    @FocusState private var focus: ModuleID?

    var body: some View {
        let selected = host.currentTab
        HStack(spacing: 2) {
            ForEach(items) { item in
                button(item, isSelected: item.id == selected)
            }
        }
        // Keeps the end buttons inside the round ends of the bar, as `tabBarFrame(tabs:)` counts.
        .padding(.horizontal, 5)
        .onChange(of: focus) { _, tab in focused(tab) }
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
                .font(isSelected ? Theme.Fonts.tabSelected : Theme.Fonts.tab)
                .foregroundStyle(isSelected ? theme.accent : theme.textSecondary)
                // Narrower when there are so many that they would not fit, never under 24 pt.
                .frame(minWidth: 24, maxWidth: 50)
                .frame(height: 28)
                // Placed from the middle, so that it stays off the symbol on a narrow button.
                .overlay(alignment: .top) { badge(item.badge) }
        }
        .buttonStyle(.notch(isSelected ? .selected : .plain))
        .focused($focus, equals: item.id)
        .background(HoverTracker(isHovered: Binding { false } set: { hovered(item.id, $0) }))
        .accessibilityLabel(title)
        .accessibilityValue(item.badge.map { $0.formatted(.number.locale(host.l10n.locale)) } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func badge(_ count: Int?) -> some View {
        if let count {
            Text(count, format: .number)
                .font(Theme.Fonts.detailEmphasis.monospacedDigit())
                .foregroundStyle(theme.onAccent)
                .padding(.horizontal, 4)
                .frame(minWidth: 15, minHeight: 15)
                .background(theme.accentFill, in: Capsule())
                .overlay {
                    if let edge = theme.accentFillStroke {
                        Ring(width: 1).fill(edge, style: FillStyle(eoFill: true))
                    }
                }
                .offset(x: 13, y: -3)
        }
    }

    private var items: [Item] {
        host.tabModules.compactMap { module in
            module.tab.map { Item(id: module.id, tab: $0, badge: module.badge.flatMap { $0 > 0 ? $0 : nil }) }
        }
    }

    private struct Item: Identifiable {
        let id: ModuleID
        let tab: ModuleTab
        let badge: Int?
    }
}
