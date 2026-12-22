#if DEBUG
import NotchCore
import SwiftUI

/// Cards as the features might draw them, to judge how Home composes. Not the real ones.
struct SampleMusicCard: View {
    let title: String
    let artist: String
    @Environment(\.theme) private var theme

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(theme.textSecondary.opacity(0.25))
                        .frame(width: 44, height: 44)
                        .overlay { Image(systemName: "music.note").foregroundStyle(theme.textSecondary) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(Theme.Fonts.emphasis)
                        Text(artist).font(Theme.Fonts.detail).foregroundStyle(theme.textSecondary)
                    }
                    .lineLimit(1)
                }
                HStack(spacing: 14) {
                    IconButton(symbol: "backward.fill", label: "previous") {}
                    IconButton(symbol: "pause.fill", label: "pause", size: 30) {}
                    IconButton(symbol: "forward.fill", label: "next") {}.disabled(true)
                }
                .frame(maxWidth: .infinity)
                // Transport controls keep their order in Arabic.
                .environment(\.layoutDirection, .leftToRight)
            }
        }
    }
}

struct SampleTimerCard: View {
    let label: String
    let seconds: Int
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Duration.seconds(seconds), format: .time(pattern: .minuteSecond).locale(locale))
                        .font(.system(size: 30, weight: .medium).monospacedDigit())
                    Text(label).font(Theme.Fonts.detail).foregroundStyle(theme.textSecondary)
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    IconButton(symbol: "pause.fill", label: "pause", kind: .prominent, size: 30) {}
                    IconButton(symbol: "arrow.counterclockwise", label: "reset", kind: .selected, size: 30) {}
                }
            }
        }
    }
}

struct SampleEventCard: View {
    let title: String
    let time: String
    let countdown: String
    @Environment(\.theme) private var theme

    var body: some View {
        Button {} label: {
            Card {
                VStack(alignment: .leading, spacing: 2) {
                    Text(countdown).font(Theme.Fonts.title).foregroundStyle(theme.accent)
                    Spacer(minLength: 0)
                    Text(title).font(Theme.Fonts.emphasis).lineLimit(2)
                    Text(time).font(Theme.Fonts.detail).foregroundStyle(theme.textSecondary)
                }
                .frame(maxHeight: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.notch(.card))
    }
}
#endif
