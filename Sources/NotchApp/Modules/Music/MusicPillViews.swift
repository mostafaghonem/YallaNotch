import AppKit
import SwiftUI

/// The pill's leading side.
struct MusicPillArtwork: View {
    let music: MusicModule

    var body: some View {
        MusicArtwork(music: music, side: 20)
            .accessibilityElement()
            .accessibilityLabel(music.track?.title ?? "")
    }
}

/// The pill's trailing side.
struct MusicPillBars: View {
    let music: MusicModule

    var body: some View {
        let isPlaying = music.track?.isPlaying ?? false
        PillBars(
            isPlaying: isPlaying, isStill: music.fixedDate != nil,
            label: music.l10n(isPlaying ? "pill.playing" : "pill.paused", table: "Music"))
    }
}

/// The bars say only that something is playing: they move on their own and do not measure the
/// sound.
struct PillBars: View {
    /// Of the full height, as the bars stand when still.
    private static let playing: [CGFloat] = [0.5, 1, 0.65, 0.85]
    private static let paused: [CGFloat] = [0.4, 0.65, 0.45, 0.55]

    let isPlaying: Bool
    /// In snapshots.
    let isStill: Bool
    let label: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if isPlaying && !reduceMotion && !isStill {
                MovingBars(color: theme.tint(.green))
            } else {
                HStack(spacing: MovingBars.spacing) {
                    ForEach(Array((isPlaying ? Self.playing : Self.paused).enumerated()), id: \.offset) { bar in
                        Capsule()
                            .fill(isPlaying ? theme.tint(.green) : theme.textSecondary)
                            .frame(width: MovingBars.barWidth, height: MovingBars.height * bar.element)
                    }
                }
            }
        }
        .frame(width: MovingBars.width, height: MovingBars.height)
        .accessibilityElement()
        .accessibilityLabel(label)
    }
}

/// Core Animation moves these in the system's render server, so the app does no work per frame.
private struct MovingBars: NSViewRepresentable {
    static let barWidth: CGFloat = 2.5
    static let spacing: CGFloat = 2
    static let height: CGFloat = 14
    static let width = barWidth * 4 + spacing * 3

    let color: Color

    func makeNSView(context: Context) -> BarsView {
        BarsView()
    }

    func updateNSView(_ view: BarsView, context: Context) {
        view.color = NSColor(color).cgColor
    }

    final class BarsView: NSView {
        /// One slow swell for each bar, out of step with the others.
        private static let swells: [(scales: [CGFloat], seconds: CFTimeInterval)] = [
            ([0.35, 0.8, 0.45, 0.6, 0.35], 2.2), ([0.6, 0.4, 1, 0.55, 0.6], 2.6),
            ([0.45, 0.9, 0.35, 0.7, 0.45], 1.9), ([0.7, 0.35, 0.6, 0.95, 0.7], 2.4),
        ]

        private let bars = swells.map { _ in CALayer() }

        var color: CGColor? {
            didSet { bars.forEach { $0.backgroundColor = color } }
        }

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for (index, bar) in bars.enumerated() {
                bar.frame = CGRect(
                    x: CGFloat(index) * (MovingBars.barWidth + MovingBars.spacing), y: 0,
                    width: MovingBars.barWidth, height: MovingBars.height)
                bar.cornerRadius = MovingBars.barWidth / 2
                layer?.addSublayer(bar)
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// A layer loses its animations when it leaves its window.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            for (bar, swell) in zip(bars, Self.swells) {
                let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
                animation.values = swell.scales
                animation.duration = swell.seconds
                animation.calculationMode = .cubic
                animation.repeatCount = .infinity
                animation.isRemovedOnCompletion = false
                bar.add(animation, forKey: "swell")
            }
        }
    }
}
