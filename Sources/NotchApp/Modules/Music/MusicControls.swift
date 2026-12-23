import SwiftUI

/// Previous, play or pause, next. The same order in every language.
struct MusicControls: View {
    let music: MusicModule
    /// On a card the buttons are filled as its others are, and play and pause is told apart by size.
    var isOnCard = false

    var body: some View {
        let track = music.track
        let isPlaying = track?.isPlaying ?? false
        HStack(spacing: 12) {
            IconButton(
                symbol: "backward.fill", label: label("control.previous"), kind: skipKind, size: 28,
                action: music.previous)
                .disabled(!(track?.canSkipBack ?? false))
            IconButton(
                symbol: isPlaying ? "pause.fill" : "play.fill",
                label: label(isPlaying ? "control.pause" : "control.play"),
                kind: isOnCard ? .control : .prominent, size: 30, action: music.togglePlayPause)
                .imageScale(isOnCard ? .large : .medium)
            IconButton(
                symbol: "forward.fill", label: label("control.next"), kind: skipKind, size: 28, action: music.next)
                .disabled(!(track?.canSkipForward ?? false))
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private var skipKind: NotchButtonStyle.Kind {
        isOnCard ? .control : .plain
    }

    private func label(_ key: String) -> String {
        music.l10n(key, table: "Music")
    }
}
