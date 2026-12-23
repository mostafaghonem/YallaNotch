import NotchCore
import SwiftUI

/// One copy. A click copies it again. Pointing at it, or the keyboard being on it, swaps its age
/// for pin and delete.
struct ClipboardCardView: View {
    let module: ClipboardModule
    let entry: ClipboardEntry
    let now: Date
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var layoutDirection

    private static let width: CGFloat = 176
    private static let footerHeight: CGFloat = 24
    /// What the card's padding, its footer and the space between leave.
    private static let previewHeight =
        ClipboardTabView.rowHeight - 2 * Theme.Metrics.cardPadding + 4 - footerHeight - 4
    private static let previewWidth = width - 2 * Theme.Metrics.cardPadding
    /// The longer side of a thumbnail, at two pixels a point.
    private static let thumbnailPixels = Int(previewWidth * 2)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        let isFocused = module.focused == entry.id
        let showsActions = isFocused || module.hovered == entry.id
        Button {
            module.clicked(entry.id)
        } label: {
            card(showsActions: showsActions)
        }
        .buttonStyle(.notch(.card))
        .accessibilityLabel(spoken)
        .accessibilityValue(entry.isPinned ? module.context.l10n.joined([age, text("pinned")]) : age)
        .accessibilityHint(text("copy.hint"))
        .accessibilityAddTraits(isFocused ? .isSelected : [])
        .accessibilityActions {
            Button(pinTitle) { module.togglePin(entry) }
            Button(text("delete")) { module.delete(entry.id) }
        }
        .overlay {
            if isFocused {
                shape.strokeBorder(theme.accent, lineWidth: 2).allowsHitTesting(false)
            }
        }
        // Beside the card's button, not inside it, so that a click reaches them.
        .overlay(alignment: .bottomTrailing) {
            if showsActions { actions }
        }
        .frame(width: Self.width, height: ClipboardTabView.rowHeight)
        .background(HoverTracker(isHovered: Binding(
            get: { module.hovered == entry.id }, set: { module.hover(entry.id, $0) })))
        .task(id: entry.id) { await module.loadThumbnail(entry, maxPixel: Self.thumbnailPixels) }
    }

    private func card(showsActions: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            preview
                .frame(width: Self.previewWidth, height: Self.previewHeight, alignment: .topLeading)
                .clipped()
            footer(showsActions: showsActions)
                .frame(height: Self.footerHeight)
        }
        // The footer sits closer to the edge than the text above.
        .padding(.top, Theme.Metrics.cardPadding - 2)
        .padding(.bottom, Theme.Metrics.cardPadding - 6)
        .padding(.horizontal, Theme.Metrics.cardPadding)
        .foregroundStyle(theme.textPrimary)
        .background(theme.card, in: RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
                .strokeBorder(theme.cardStroke, lineWidth: 1)
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch entry.kind {
        case .text:
            let words = entry.preview ?? ""
            written(words, lines: 4)
                .environment(\.layoutDirection, direction(of: words))
        case .link:
            let parts = entry.linkParts
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Image(systemName: "link")
                        .font(Theme.Fonts.icon)
                        .foregroundStyle(theme.tint(.blue))
                        .accessibilityHidden(true)
                    // The end of a long host says whose it is.
                    Text(parts?.host ?? "")
                        .font(Theme.Fonts.emphasis)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Text(parts?.rest ?? "")
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(3)
                    .typesettingLanguage(Locale.Language(identifier: "zxx"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // An address runs left to right in every language.
            .environment(\.layoutDirection, .leftToRight)
        case .image:
            Group {
                if let image = module.thumbnails[entry.id] {
                    Image(decorative: image, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: "photo")
                        .font(Theme.Fonts.title)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func written(_ words: String, lines: Int) -> some View {
        Text(words)
            .font(Theme.Fonts.body)
            .lineLimit(lines)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func direction(of words: String) -> LayoutDirection {
        switch TextDirection.of(words) {
        case .leftToRight: .leftToRight
        case .rightToLeft: .rightToLeft
        case nil: layoutDirection
        }
    }

    private func footer(showsActions: Bool) -> some View {
        HStack(spacing: 4) {
            if module.copied == entry.id {
                Label(text("copied"), systemImage: "checkmark.circle.fill")
                    .font(Theme.Fonts.detailEmphasis)
                    .foregroundStyle(theme.positive)
            } else {
                // The pin button says it while it shows.
                if entry.isPinned && !showsActions {
                    Image(systemName: "pin.fill")
                        .font(Theme.Fonts.detail)
                        .foregroundStyle(theme.tint(.blue))
                }
                Text(age)
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
    }

    private var actions: some View {
        HStack(spacing: 4) {
            IconButton(symbol: entry.isPinned ? "pin.slash.fill" : "pin", label: pinTitle, kind: .control, size: 24) {
                module.togglePin(entry)
            }
            IconButton(symbol: "trash", label: text("delete"), kind: .control, size: 24) { module.delete(entry.id) }
        }
        .foregroundStyle(theme.textPrimary)
        .padding(.trailing, 8)
        .padding(.bottom, Theme.Metrics.cardPadding - 6)
    }

    private var pinTitle: String {
        text(entry.isPinned ? "unpin" : "pin")
    }

    private var spoken: String {
        entry.preview ?? text("picture")
    }

    /// Whole minutes, hours or days, in the app's language.
    private var age: String {
        let minutes = Int(now.timeIntervalSince(entry.copiedAt) / 60)
        guard minutes >= 1 else { return text("now") }
        let whole = minutes < 60 ? minutes * 60 : minutes < 1440 ? minutes / 60 * 3600 : minutes / 1440 * 86400
        return Duration.seconds(whole).formatted(
            .units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 1)
                .locale(module.context.l10n.locale))
    }

    private func text(_ key: String) -> String {
        module.context.l10n(key, table: "Clipboard")
    }
}
