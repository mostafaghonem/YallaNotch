import NotchCore
import SwiftUI

/// The open tab: the picture, the names, the position and the controls.
struct MusicTabView: View {
    let music: MusicModule
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if music.isUnavailable {
                unavailable
            } else if let track = music.track {
                player(track)
            } else {
                nothingPlaying
            }
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    private func player(_ track: NowPlayingState) -> some View {
        HStack(spacing: 16) {
            MusicArtwork(music: music, side: MusicArtwork.tabSide)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                names(track)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                if let duration = track.duration {
                    MusicProgress(music: music, track: track, duration: duration)
                    Spacer(minLength: 0)
                }
                MusicControls(music: music)
            }
            .frame(height: MusicArtwork.tabSide)
        }
    }

    private func names(_ track: NowPlayingState) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(track.title)
                .font(Theme.Fonts.title)
            HStack(spacing: 5) {
                if let source = music.source {
                    Image(nsImage: source.icon)
                        .resizable()
                        .frame(width: 16, height: 16)
                        .help(source.name)
                        .accessibilityLabel(source.name)
                }
                Text(track.artist)
                    .font(Theme.Fonts.body)
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(minHeight: 16)
        }
        .lineLimit(1)
    }

    private var nothingPlaying: some View {
        VStack(spacing: 6) {
            Image(systemName: "music.note")
                .font(Theme.Fonts.number)
                .accessibilityHidden(true)
            Text(music.l10n("empty.title", table: "Music"))
                .font(Theme.Fonts.emphasis)
        }
        .foregroundStyle(theme.textSecondary)
        .accessibilityElement(children: .combine)
    }

    private var unavailable: some View {
        VStack(spacing: 4) {
            Text(music.l10n("unavailable.title", table: "Music"))
                .font(Theme.Fonts.emphasis)
            Text(music.l10n("unavailable.detail", table: "Music"))
                .font(Theme.Fonts.detail)
                .foregroundStyle(theme.textSecondary)
            Button(action: music.retry) {
                Text(music.l10n("unavailable.retry", table: "Music"))
                    .font(Theme.Fonts.emphasis)
                    .padding(.horizontal, 14)
                    .frame(height: 28)
            }
            .buttonStyle(.notch(.prominent))
            .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
    }
}
