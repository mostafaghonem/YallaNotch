import SwiftUI

/// One of the two answers to a question in the panel. The one that loses something is written in
/// the critical colour, after a symbol; the one in effect has an accent ring.
struct AnswerButton: View {
    let title: String
    var symbol: String?
    var isDestructive = false
    let isChosen: Bool
    let height: CGFloat
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
            .font(Theme.Fonts.emphasis)
            .foregroundStyle(isDestructive ? theme.critical : theme.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: height)
        }
        .buttonStyle(.notch(.control))
        .overlay {
            if isChosen {
                Ring(width: 1.5).fill(theme.accent, style: FillStyle(eoFill: true)).allowsHitTesting(false)
            }
        }
        .fixedSize()
    }
}
