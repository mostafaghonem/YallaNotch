import SwiftUI

/// What stands where there is nothing to list, or no permission to: a symbol, a sentence, perhaps
/// a second line and one action, centred in the space it is given.
struct EmptyState<Action: View>: View {
    let symbol: String
    let message: String
    var detail: String?
    @ViewBuilder var action: Action
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(Theme.Fonts.title)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.bottom, 2)
                    .accessibilityHidden(true)
                Text(message)
                    .font(Theme.Fonts.emphasis)
                    .foregroundStyle(theme.textPrimary)
                if let detail {
                    Text(detail)
                        .font(Theme.Fonts.detail)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .lineLimit(2)
            // Its full height, or a long line is cut short where there is room for two.
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 420)
            .accessibilityElement(children: .combine)
            action
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyState where Action == EmptyView {
    init(symbol: String, message: String, detail: String? = nil) {
        self.init(symbol: symbol, message: message, detail: detail) { EmptyView() }
    }
}

/// The one action of an empty state.
struct EmptyStateButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.Fonts.emphasis)
                .padding(.horizontal, 14)
                .frame(height: 28)
        }
        .buttonStyle(.notch(.prominent))
    }
}
