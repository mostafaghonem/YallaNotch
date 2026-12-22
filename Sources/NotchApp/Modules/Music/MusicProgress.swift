import NotchCore
import SwiftUI

/// Time passed, the bar, time left. Left to right in every language, like the transport controls.
/// Only for a track of known length.
struct MusicProgress: View {
    let music: MusicModule
    let track: NowPlayingState
    let duration: TimeInterval
    @Environment(\.locale) private var locale
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if let date = music.fixedDate {
                row(at: date)
            } else if track.isPlaying {
                // Ticks only here, so only while this is on screen and the music runs.
                TimelineView(.periodic(from: track.timestamp, by: 0.5)) { row(at: $0.date) }
            } else {
                row(at: track.timestamp)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func row(at date: Date) -> some View {
        // A timeline's date can be a little behind a position that has just arrived.
        let position = music.position(at: max(date, track.timestamp))
        let elapsed = time(position.rounded(.down))
        let total = time(duration.rounded(.down))
        return HStack(spacing: 8) {
            label(elapsed, width: total, alignment: .leading)
            bar(fraction: position / duration)
                .accessibilityElement()
                .accessibilityLabel(music.l10n("progress.label", table: "Music"))
                .accessibilityValue(music.l10n("progress.value", table: "Music", elapsed, total))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: music.skip(by: 10)
                    case .decrement: music.skip(by: -10)
                    @unknown default: break
                    }
                }
            label(
                music.l10n("progress.remaining", table: "Music", time(duration.rounded(.down) - position.rounded(.down))),
                width: music.l10n("progress.remaining", table: "Music", total), alignment: .trailing)
        }
    }

    /// As wide as its longest value, so that the bar does not move as digits come and go.
    private func label(_ text: String, width: String, alignment: Alignment) -> some View {
        Text(width)
            .hidden()
            .overlay(alignment: alignment) { Text(text).fixedSize() }
            .font(Theme.Fonts.detail.monospacedDigit())
            .foregroundStyle(theme.textSecondary)
            .lineLimit(1)
            .accessibilityHidden(true)
    }

    private func bar(fraction: Double) -> some View {
        GeometryReader { area in
            let knob: CGFloat = 10
            let width = area.size.width
            let filled = width * min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(theme.textSecondary.opacity(0.3)).frame(height: 4)
                Capsule().fill(theme.textPrimary).frame(width: filled, height: 4)
                if track.canSeek {
                    Circle()
                        .fill(theme.textPrimary)
                        .frame(width: knob, height: knob)
                        .offset(x: min(max(filled - knob / 2, 0), width - knob))
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { music.scrub(to: $0.location.x / width * duration) }
                .onEnded { _ in music.endScrub() },
                including: track.canSeek ? .all : .none)
        }
        // A target of full height around a thin line.
        .frame(height: 24)
    }

    private func time(_ seconds: TimeInterval) -> String {
        // Hours only where there are some: a long track starts at 0:00 like any other.
        let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(max(seconds, 0)).formatted(.time(pattern: pattern).locale(locale))
    }
}
