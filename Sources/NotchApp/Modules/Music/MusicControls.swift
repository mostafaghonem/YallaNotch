import SwiftUI

/// Previous, play or pause, next. The same order in every language.
struct MusicControls: View {
    let music: MusicModule
    /// On Home, the accent marks only what is running, so play and pause are told apart by size.
    var isOnCard = false

    var body: some View {
        let track = music.track
        let isPlaying = track?.isPlaying ?? false
        HStack(spacing: 12) {
            IconButton(symbol: "backward.fill", label: label("control.previous"), size: 28, action: music.previous)
                .disabled(!(track?.canSkipBack ?? false))
            IconButton(
                symbol: isPlaying ? "pause.fill" : "play.fill",
                label: label(isPlaying ? "control.pause" : "control.play"),
                kind: isOnCard ? .plain : .prominent, size: 30, action: music.togglePlayPause)
                .imageScale(isOnCard ? .large : .medium)
            IconButton(symbol: "forward.fill", label: label("control.next"), size: 28, action: music.next)
                .disabled(!(track?.canSkipForward ?? false))
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func label(_ key: String) -> String {
        music.l10n(key, table: "Music")
    }
}
