import NotchCore
import SwiftUI

struct AppearancePane: View {
    let settings: AppSettings
    let l10n: L10n
    @Environment(\.accessibilityReduceTransparency) private var systemReducesTransparency
    #if DEBUG
    @Environment(\.forcedAccessibility) private var forced
    #endif

    private var reducesTransparency: Bool {
        #if DEBUG
        if forced.reducedTransparency { return true }
        #endif
        return systemReducesTransparency
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    ForEach(ThemeID.allCases, id: \.self) { id in
                        ThemeChoice(
                            id: id, name: text("theme.\(id.rawValue)"), isSelected: settings.theme == id,
                            select: { settings.theme = id })
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(text("theme"))
            } header: {
                Text(text("theme"))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(text("theme.closed"))
                    if reducesTransparency {
                        Text(text("theme.reduced"))
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func text(_ key: String) -> String {
        l10n(key, table: "Settings")
    }
}

/// One theme to choose: a small open notch in its colours, then its name. The chosen one has a
/// check mark, a ring and a heavier name, so it does not rest on colour.
private struct ThemeChoice: View {
    let id: ThemeID
    let name: String
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        let frame = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: select) {
            VStack(spacing: 8) {
                ThemePreview(id: id)
                    .frame(height: 96)
                    .clipShape(frame)
                    .overlay(frame.strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.15),
                        lineWidth: isSelected ? 3 : 1))
                    .accessibilityHidden(true)
                HStack(spacing: 5) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                    Text(name).fontWeight(isSelected ? .semibold : .regular)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The open surface in miniature, drawn from the theme's own colours over a stand-in desktop.
private struct ThemePreview: View {
    let id: ThemeID
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    #if DEBUG
    @Environment(\.forcedAccessibility) private var forced
    #endif

    var body: some View {
        let theme = previewTheme
        ZStack(alignment: .top) {
            // Flat shapes, so that glass has something to let through.
            Theme.PreviewDesktop.ground
            GeometryReader { area in
                Circle().fill(Theme.PreviewDesktop.warm)
                    .frame(width: area.size.width * 0.6)
                    .position(x: area.size.width * 0.2, y: area.size.height * 0.55)
                Circle().fill(Theme.PreviewDesktop.cool)
                    .frame(width: area.size.width * 0.5)
                    .position(x: area.size.width * 0.85, y: area.size.height * 0.25)
            }
            VStack(spacing: 4) {
                panel(theme)
                tabs(theme)
            }
            .padding(.horizontal, 10)
            // The camera housing, black in every theme.
            UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5)
                .fill(.black)
                .frame(width: 44, height: 11)
        }
        .environment(\.colorScheme, theme.colorScheme)
    }

    private var previewTheme: Theme {
        var increased = contrast == .increased
        var reduced = reduceTransparency
        #if DEBUG
        increased = increased || forced.increasedContrast
        reduced = reduced || forced.reducedTransparency
        #endif
        return Theme(id, increasedContrast: increased, reduceTransparency: reduced)
    }

    private func panel(_ theme: Theme) -> some View {
        HStack(spacing: 4) {
            card(theme) {
                bar(theme.textPrimary, width: 30, height: 9)
                bar(theme.textSecondary, width: 22, height: 4)
            }
            card(theme) {
                bar(theme.textPrimary, width: 26, height: 5)
                bar(theme.accentFill, width: 34, height: 5)
            }
        }
        .padding(EdgeInsets(top: 17, leading: 7, bottom: 7, trailing: 7))
        .frame(height: 64)
        .background(
            theme.surface.opacity(theme.surfaceOpacity),
            in: UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .continuous))
    }

    private func card(_ theme: Theme, @ViewBuilder content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return VStack(alignment: .leading, spacing: 4, content: content)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.leading, 6)
            .background(theme.card, in: shape)
            .overlay(shape.strokeBorder(theme.cardStroke, lineWidth: 1))
    }

    private func tabs(_ theme: Theme) -> some View {
        HStack(spacing: 3) {
            Capsule().fill(theme.selection)
                .overlay {
                    if let ring = theme.selectionStroke { Ring(width: 1).fill(ring, style: FillStyle(eoFill: true)) }
                }
                .overlay(Circle().fill(theme.accent).frame(width: 5, height: 5))
                .frame(width: 18, height: 11)
            ForEach(0..<2, id: \.self) { _ in
                Circle().fill(theme.textSecondary).frame(width: 5, height: 5).frame(width: 14)
            }
        }
        .padding(2)
        .background(theme.surface.opacity(theme.surfaceOpacity), in: Capsule())
    }

    private func bar(_ colour: Color, width: CGFloat, height: CGFloat) -> some View {
        Capsule().fill(colour).frame(width: width, height: height)
    }
}
