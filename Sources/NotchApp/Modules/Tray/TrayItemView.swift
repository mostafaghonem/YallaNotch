import NotchCore
import SwiftUI

/// One file: its picture and name. Hovering swaps the name for what can be done with it.
struct TrayItemView: View {
    let module: TrayModule
    let item: TrayItem
    @Environment(\.theme) private var theme

    private static let width: CGFloat = 108
    private static let nameHeight: CGFloat = 30

    var body: some View {
        let isMissing = module.store.missing.contains(item.id)
        let isHovered = module.hoveredItem == item.id
        let image = module.thumbnails[item.path]
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(spacing: 4) {
            picture(image, isMissing: isMissing)
                .frame(width: TrayTabView.thumbnailSide, height: TrayTabView.thumbnailSide)
            name(isMissing: isMissing)
                .frame(height: Self.nameHeight, alignment: .top)
                .opacity(isHovered ? 0 : 1)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 3)
        .frame(width: Self.width)
        .background(isHovered ? theme.card : .clear, in: shape)
        .overlay {
            TrayItemHandle(
                module: module, path: isMissing ? nil : item.path, image: image,
                toolTip: isMissing
                    ? module.context.l10n("item.missing.help", table: "Tray", TrayName.display(item.name))
                    : TrayName.display(item.name),
                actions: actions(isMissing: isMissing), hovered: { module.hover(item.id, $0) },
                clicked: { module.clicked(item.id) }, isFocused: module.focusedItem == item.id)
        }
        .overlay {
            if module.focusedItem == item.id {
                shape.strokeBorder(theme.accent, lineWidth: 2).allowsHitTesting(false)
            }
        }
        // Over the handle, where the name was, so that a click reaches them.
        .overlay(alignment: .bottom) {
            if isHovered { buttons(isMissing: isMissing) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(TrayName.display(item.name))
        .accessibilityValue(isMissing ? text("item.missing") : "")
        .accessibilityAddTraits(module.focusedItem == item.id ? .isSelected : [])
        .accessibilityActions {
            ForEach(Array(actions(isMissing: isMissing).enumerated()), id: \.offset) { _, action in
                if action.isEnabled {
                    Button(action.title, action: action.perform)
                }
            }
        }
    }

    private func text(_ key: String) -> String {
        module.context.l10n(key, table: "Tray")
    }

    /// A missing file can only be removed.
    private func actions(isMissing: Bool) -> [TrayAction] {
        let remove = TrayAction(title: text("item.remove")) { module.remove(item.id) }
        guard !isMissing else { return [remove] }
        return [
            TrayAction(title: text("item.airdrop"), isEnabled: module.isAirDropAvailable) {
                module.sendByAirDrop(item.id)
            },
            TrayAction(title: text("item.reveal")) { module.reveal(item.id) },
            remove,
        ]
    }

    @ViewBuilder
    private func picture(_ image: NSImage?, isMissing: Bool) -> some View {
        if isMissing {
            // A shape and a symbol of its own, so that colour is not what says it.
            Image(systemName: "questionmark.folder")
                .font(Theme.Fonts.title)
                .foregroundStyle(theme.warning)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(theme.warning, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
        } else if let image {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            Image(systemName: "doc")
                .font(Theme.Fonts.title)
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func name(isMissing: Bool) -> some View {
        VStack(spacing: 1) {
            Text(TrayName.display(item.name))
                // No language, so no hyphen that is not in the name.
                .typesettingLanguage(Locale.Language(identifier: "zxx"))
                .foregroundStyle(isMissing ? theme.textSecondary : theme.textPrimary)
                .lineLimit(isMissing ? 1 : 2)
                // Its full height, or it settles for one line.
                .fixedSize(horizontal: false, vertical: true)
            if isMissing {
                Text(text("item.missing"))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.warning)
                    .lineLimit(1)
            }
        }
        .font(Theme.Fonts.detail)
        .truncationMode(.middle)
        .multilineTextAlignment(.center)
    }

    private func buttons(isMissing: Bool) -> some View {
        HStack(spacing: 2) {
            if !isMissing {
                IconButton(
                    symbol: "dot.radiowaves.left.and.right", label: text("item.airdrop"), size: 24
                ) { module.sendByAirDrop(item.id) }
                    .disabled(!module.isAirDropAvailable)
                IconButton(symbol: "magnifyingglass", label: text("item.reveal"), size: 24) { module.reveal(item.id) }
            }
            IconButton(symbol: "xmark", label: text("item.remove"), size: 24) { module.remove(item.id) }
        }
        .frame(height: Self.nameHeight)
        .padding(.bottom, 4)
    }
}
