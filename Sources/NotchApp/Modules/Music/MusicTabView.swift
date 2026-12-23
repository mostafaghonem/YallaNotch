import NotchCore
import SwiftUI

/// The open tab: what plays on the Mac, or the Quran radio.
struct MusicTabView: View {
    let music: MusicModule
    @Environment(\.theme) private var theme

    var body: some View {
        @Bindable var music = music
        VStack(spacing: Theme.Metrics.cardSpacing) {
            InnerTabs(
                items: [
                    .init(id: .music, title: music.l10n("page.music", table: "Music"), symbol: "music.note"),
                    .init(
                        id: .radio, title: music.l10n("page.radio", table: "Music"),
                        symbol: "dot.radiowaves.left.and.right"),
                ],
                selection: $music.page, label: music.l10n("page.label", table: "Music"))
            page
                .frame(maxWidth: .infinity)
                .frame(height: MusicArtwork.tabSide)
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    @ViewBuilder
    private var page: some View {
        if music.page == .radio {
            RadioPage(music: music)
        } else if music.isUnavailable {
            unavailable
        } else if let track = music.track {
            player(track)
        } else {
            nothingPlaying
        }
    }

    private func player(_ track: NowPlayingState) -> some View {
        HStack(spacing: 20) {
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
        EmptyState(symbol: "music.note", message: music.l10n("empty.title", table: "Music"))
    }

    private var unavailable: some View {
        EmptyState(
            symbol: "exclamationmark.triangle", message: music.l10n("unavailable.title", table: "Music"),
            detail: music.l10n("unavailable.detail", table: "Music")
        ) {
            EmptyStateButton(title: music.l10n("unavailable.retry", table: "Music"), action: music.retry)
        }
    }
}
