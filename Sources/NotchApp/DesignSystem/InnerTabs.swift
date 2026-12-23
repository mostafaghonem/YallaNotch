import SwiftUI

/// The tabs inside a tab: a row of capsules, one of them chosen. The chosen one is filled and
/// heavier, and Increase Contrast rings it.
struct InnerTabs<ID: Hashable>: View {
    struct Item: Identifiable {
        let id: ID
        let title: String
        var symbol: String?
        /// Set for one that cannot be chosen now: why, shown as its help.
        var disabledHelp: String?
    }

    let items: [Item]
    @Binding var selection: ID
    /// What VoiceOver calls the group.
    let label: String
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items) { item in
                button(item, isSelected: item.id == selection)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func button(_ item: Item, isSelected: Bool) -> some View {
        Button {
            selection = item.id
        } label: {
            HStack(spacing: 5) {
                if let symbol = item.symbol {
                    Image(systemName: symbol).accessibilityHidden(true)
                }
                // As wide as when chosen, so that a choice moves nothing.
                ZStack {
                    Text(item.title).fontWeight(.semibold).hidden()
                    Text(item.title).fontWeight(isSelected ? .semibold : .regular)
                }
                .lineLimit(1)
            }
            .font(Theme.Fonts.detail)
            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, 12)
            .frame(height: 24)
        }
        .buttonStyle(.notch(isSelected ? .selected : .control))
        .disabled(item.disabledHelp != nil)
        .help(item.disabledHelp ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
