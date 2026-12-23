import NotchCore
import SwiftUI

private let radioSymbol = "dot.radiowaves.left.and.right"

/// The tab's radio page, laid out like the music page beside it: the station where the picture
/// is, then its name and state, the one large button and the volume.
struct RadioPage: View {
    let music: MusicModule
    @Environment(\.theme) private var theme

    private static let buttonSide: CGFloat = 40

    var body: some View {
        let status = music.radio.status
        HStack(spacing: 20) {
            RadioMark(
                isOn: status != .off && !status.isFailure, side: MusicArtwork.tabSide, fill: theme.card,
                font: Theme.Fonts.clock)
            VStack(spacing: 0) {
                heading(status)
                Spacer(minLength: 0)
                buttons(status)
                    .frame(height: Self.buttonSide)
                Spacer(minLength: 0)
                Group {
                    if status.isFailure {
                        Text(text(status == .offline ? "radio.offline.detail" : "radio.unreachable.detail"))
                            .font(Theme.Fonts.detail)
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                    } else {
                        RadioVolume(music: music)
                    }
                }
                .frame(height: 20)
                Spacer(minLength: 0)
                Text(text("radio.internet"))
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: MusicArtwork.tabSide)
        }
    }

    private func heading(_ status: RadioState.Status) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(text("page.radio"))
                    .font(Theme.Fonts.title)
                Text(text("radio.city"))
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            // Off says itself: the button offers to play.
            if status != .off {
                RadioStatusLine(music: music, status: status)
            }
        }
    }

    @ViewBuilder
    private func buttons(_ status: RadioState.Status) -> some View {
        if status.isFailure {
            HStack(spacing: 8) {
                EmptyStateButton(title: text("radio.retry"), action: music.playRadio)
                IconButton(
                    // Filled as a chosen one is: in the white theme a control's fill is the surface's.
                    symbol: "stop.fill", label: text("radio.stop"), kind: .selected, size: 28, action: music.stopRadio)
            }
        } else {
            IconButton(
                symbol: status == .off ? "play.fill" : "stop.fill",
                label: text(status == .off ? "radio.play" : "radio.stop"), kind: .prominent, size: Self.buttonSide,
                action: status == .off ? music.playRadio : music.stopRadio)
                .imageScale(.large)
        }
    }

    private func text(_ key: String) -> String {
        music.l10n(key, table: "Music")
    }
}

/// The card on Home while the radio is on, in the place of the music's. A click on it opens the
/// radio; the buttons are beside that button, not in it.
struct RadioCard: View {
    let music: MusicModule
    @Environment(\.theme) private var theme

    var body: some View {
        let status = music.radio.status
        Button(action: music.openRadio) {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    // On a narrow card the mark gives way, or the station's name would be cut.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            RadioMark(
                                isOn: !status.isFailure, side: 32, fill: theme.control, font: Theme.Fonts.title)
                            name.lineLimit(1)
                        }
                        name.lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    RadioStatusLine(music: music, status: status)
                    Spacer(minLength: 4)
                    // Room for the buttons, which lie over the card.
                    Color.clear.frame(height: Theme.Metrics.cardControlHeight)
                }
            }
        }
        .buttonStyle(.notch(.card))
        .accessibilityHint(music.l10n("card.openRadio", table: "Music"))
        .accessibilitySortPriority(1)
        .overlay(alignment: .bottom) {
            HStack(spacing: 12) {
                if status.isFailure {
                    button("arrow.clockwise", "radio.retry", action: music.playRadio)
                }
                button("stop.fill", "radio.stop", action: music.stopRadio)
            }
            .padding(.bottom, Theme.Metrics.cardPadding)
        }
        .accessibilityElement(children: .contain)
    }

    private var name: some View {
        Text(music.l10n("page.radio", table: "Music"))
            .font(Theme.Fonts.emphasis)
    }

    private func button(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        IconButton(
            symbol: symbol, label: music.l10n(key, table: "Music"), kind: .control,
            size: Theme.Metrics.cardControlHeight, action: action)
    }
}

/// The pill's leading side.
struct RadioPillSymbol: View {
    let music: MusicModule
    @Environment(\.theme) private var theme

    var body: some View {
        let isFailure = music.radio.status.isFailure
        Image(systemName: isFailure ? "exclamationmark.triangle" : radioSymbol)
            .font(Theme.Fonts.icon)
            .foregroundStyle(isFailure ? theme.warning : theme.tint(.green))
            .accessibilityLabel(music.l10n("page.radio", table: "Music"))
    }
}

/// The pill's trailing side.
struct RadioPillBars: View {
    let music: MusicModule

    var body: some View {
        let status = music.radio.status
        PillBars(
            isPlaying: status == .playing, isStill: music.fixedDate != nil,
            label: music.l10n(status.textKey, table: "Music"))
    }
}

/// Stands for the station where a track has its picture.
private struct RadioMark: View {
    let isOn: Bool
    let side: CGFloat
    let fill: Color
    let font: Font
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: (side * 0.1 + 3).rounded(), style: .continuous)
        Image(systemName: radioSymbol)
            .font(font)
            .foregroundStyle(isOn ? theme.tint(.green) : theme.textSecondary)
            .frame(width: side, height: side)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(theme.cardStroke, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// What the radio is doing, in words, with a sign that does not rest on its colour.
private struct RadioStatusLine: View {
    let music: MusicModule
    let status: RadioState.Status
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            sign
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text(music.l10n(status.textKey, table: "Music"))
                .font(Theme.Fonts.detailEmphasis)
                .lineLimit(2)
                // "Reconnecting…" is wider than a narrow card at full size.
                .minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var sign: some View {
        switch status {
        case .connecting, .reconnecting:
            // The system's spinner draws nothing in a snapshot.
            if music.fixedDate == nil {
                ProgressView().controlSize(.small)
            } else {
                symbol("rays", theme.textSecondary)
            }
        case .playing:
            Circle().fill(theme.tint(.green)).frame(width: 8, height: 8)
        case .adhan: symbol("pause.fill", theme.textSecondary)
        case .offline: symbol("wifi.slash", theme.warning)
        case .unreachable: symbol("exclamationmark.triangle", theme.warning)
        case .off: symbol("stop.fill", theme.textSecondary)
        }
    }

    private func symbol(_ name: String, _ colour: Color) -> some View {
        Image(systemName: name).font(Theme.Fonts.icon).foregroundStyle(colour)
    }
}

/// The radio's own volume. Left to right in every language, like the bar of the music page.
private struct RadioVolume: View {
    let music: MusicModule
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    /// Goes back to false however the drag ends, also when it is cancelled.
    @GestureState private var isDragging = false

    var body: some View {
        let volume = music.radio.volume
        HStack(spacing: 8) {
            Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(Theme.Fonts.icon)
                .foregroundStyle(theme.textSecondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            bar(volume)
                .accessibilityRepresentation {
                    // A real slider to VoiceOver, which the drawn bar is not.
                    Slider(value: Binding(get: { volume }, set: { music.radio.volume = $0 }), in: 0...1, step: 0.1) {
                        Text(music.l10n("radio.volume", table: "Music"))
                    }
                    .accessibilityValue(volume.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func bar(_ volume: Double) -> some View {
        GeometryReader { area in
            let knob: CGFloat = 10
            let width = area.size.width
            let filled = width * volume
            ZStack(alignment: .leading) {
                Capsule().fill(theme.textSecondary.opacity(0.3)).frame(height: 4)
                Capsule().fill(theme.tint(.green)).frame(width: filled, height: 4)
                Circle()
                    .fill(theme.textPrimary)
                    .frame(width: knob, height: knob)
                    .offset(x: min(max(filled - knob / 2, 0), width - knob))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($isDragging) { _, isDragging, _ in isDragging = true }
                .onChanged {
                    music.holdVolume(true)
                    music.radio.volume = $0.location.x / width
                })
            .onChange(of: isDragging) { _, isDragging in
                if !isDragging { music.holdVolume(false) }
            }
            .onDisappear { music.holdVolume(false) }
        }
        // A target of full height around a thin line.
        .frame(height: 24)
    }
}
