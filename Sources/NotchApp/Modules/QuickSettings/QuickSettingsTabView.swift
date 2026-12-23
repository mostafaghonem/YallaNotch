import NotchCore
import SwiftUI

/// Eight tiles, four by two. The durations of Don't Sleep take the place of its row's other three
/// while they are being chosen.
struct QuickSettingsTabView: View {
    let module: QuickSettingsModule
    @Environment(\.theme) private var theme
    @Environment(\.timeZone) private var timeZone

    private static let tileHeight: CGFloat = 64

    var body: some View {
        let tiles = QuickTile.allCases
        let width =
            (Theme.Metrics.contentSize.width - 2 * Theme.Metrics.contentInset - 3 * Theme.Metrics.cardSpacing) / 4
        VStack(spacing: Theme.Metrics.cardSpacing) {
            HStack(spacing: Theme.Metrics.cardSpacing) {
                toggle(tiles[0]).frame(width: width)
                if module.showsChoices {
                    choices
                } else {
                    ForEach(tiles[1..<4], id: \.self) { toggle($0).frame(width: width) }
                }
            }
            .frame(height: Self.tileHeight)
            HStack(spacing: Theme.Metrics.cardSpacing) {
                ForEach(tiles[4...], id: \.self) { tile in
                    Group {
                        if let action = tile.action {
                            button(tile, action)
                        } else {
                            toggle(tile)
                        }
                    }
                    .frame(width: width)
                }
            }
            .frame(height: Self.tileHeight)
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    // MARK: Switches

    private func toggle(_ tile: QuickTile) -> some View {
        let model = module.model
        let isOn = model.reading(tile).isOn == true
        let state = module.state(of: tile, timeZone: timeZone)
        return Button {
            Task { await model.toggle(tile) }
        } label: {
            Card {
                HStack(spacing: 8) {
                    circle(tile, isOn: isOn)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(module.name(of: tile))
                            .font(Theme.Fonts.emphasis)
                            .lineLimit(1)
                        stateLine(tile, state)
                    }
                    Spacer(minLength: 0)
                }
                // Room for the small button that lies over the tile's end.
                .padding(.trailing, hasSideButton(tile) ? 22 : 0)
            }
        }
        .buttonStyle(.notch(.card))
        .help(tile == .keepAwake ? module.text("keepAwake.lid") : "")
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isToggle)
        .accessibilityLabel(module.name(of: tile))
        .accessibilityValue(state)
        .accessibilityAction { Task { await model.toggle(tile) } }
        .overlay(alignment: .trailing) { sideButton(tile).padding(.trailing, 6) }
    }

    private func circle(_ tile: QuickTile, isOn: Bool) -> some View {
        let isMissing = if case .unavailable = module.model.reading(tile) { true } else { false }
        return Image(systemName: tile.symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(isOn ? theme.onAccent : isMissing ? theme.textSecondary : theme.textPrimary)
            .frame(width: 36, height: 36)
            // A tile without its device has no circle to fill.
            .background(isOn ? theme.accentFill : isMissing ? .clear : theme.control, in: Circle())
            .overlay {
                if isOn, let edge = theme.accentFillStroke {
                    Circle().strokeBorder(edge, lineWidth: 1)
                } else if isMissing {
                    Circle().strokeBorder(theme.textSecondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
    }

    /// What went wrong carries a mark as well as a colour.
    private func stateLine(_ tile: QuickTile, _ state: String) -> some View {
        let isWarning = module.model.note(tile) != nil && !module.model.isBusy(tile)
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            if isWarning {
                Image(systemName: "exclamationmark.triangle.fill").imageScale(.small)
            }
            Text(state).lineLimit(2)
        }
        .font(Theme.Fonts.detail)
        .foregroundStyle(isWarning ? theme.warning : theme.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func hasSideButton(_ tile: QuickTile) -> Bool {
        tile == .keepAwake || module.model.note(tile) == .refused
    }

    @ViewBuilder
    private func sideButton(_ tile: QuickTile) -> some View {
        if tile == .keepAwake {
            IconButton(
                symbol: module.showsChoices ? "xmark" : "timer", label: module.text("keepAwake.options"),
                kind: .control, size: 24
            ) {
                module.showsChoices.toggle()
            }
        } else if module.model.note(tile) == .refused {
            IconButton(symbol: "gearshape.fill", label: module.text("settings.open"), kind: .control, size: 24)
            {
                module.openAutomationSettings()
            }
        }
    }

    private var choices: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                InnerTabs(
                    items: KeepAwake.Choice.allCases.map { .init(id: $0, title: module.title(of: $0)) },
                    selection: Binding(get: { module.model.keepAwake.choice }, set: { module.choose($0) }),
                    label: module.text("keepAwake.title"))
                Text(module.text("keepAwake.lid"))
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            // The card's own padding would not leave room for both lines.
            .padding(.vertical, -4)
        }
    }

    // MARK: Actions

    /// Without a state, filled as a button and with its label in the middle: not a switch.
    private func button(_ tile: QuickTile, _ action: QuickAction) -> some View {
        // White's control is the white of its surface, and glass's wash of it is faint.
        let fill = theme.isGlass || theme.colorScheme == .light ? theme.card : theme.control
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        return Button {
            module.model.perform(action)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: tile.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(height: 20)
                    .accessibilityHidden(true)
                Text(module.name(of: tile))
                    .font(Theme.Fonts.emphasis)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(theme.cardStroke, lineWidth: 1))
        }
        .buttonStyle(.notch(.card))
    }
}
