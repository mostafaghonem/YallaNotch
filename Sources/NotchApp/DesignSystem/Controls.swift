import AppKit
import SwiftUI

/// Every button in the panel: hover, pressed, disabled and keyboard focus, in a window that is
/// usually not key. A click never takes the keyboard.
struct NotchButtonStyle: ButtonStyle {
    enum Kind {
        /// No fill until the pointer is on it.
        case plain
        /// The chosen one of a set: filled.
        case selected
        /// Always visible: a button or field on a card, or one not chosen in a set.
        case control
        /// The one main action of a view: filled with the accent.
        case prominent
        /// The label is a whole `Card`, which only needs the feedback on top.
        case card
    }

    var kind = Kind.plain

    func makeBody(configuration: Configuration) -> some View {
        NotchButtonBody(kind: kind, configuration: configuration)
    }
}

extension ButtonStyle where Self == NotchButtonStyle {
    static var notch: NotchButtonStyle { NotchButtonStyle() }
    static func notch(_ kind: NotchButtonStyle.Kind) -> NotchButtonStyle { NotchButtonStyle(kind: kind) }
}

private struct NotchButtonBody: View {
    let kind: NotchButtonStyle.Kind
    let configuration: ButtonStyle.Configuration
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(
            cornerRadius: kind == .card ? theme.cardRadius : .infinity, style: .continuous)
        label
            // Behind the label, so that a tab's badge is not struck through.
            .background {
                if kind == .selected, let ring = theme.selectionStroke {
                    Ring(width: 1.5).fill(ring, style: FillStyle(eoFill: true))
                }
            }
            .background(fill, in: shape)
            .overlay {
                if kind == .prominent, let edge = theme.accentFillStroke {
                    Ring(width: 1).fill(edge, style: FillStyle(eoFill: true)).allowsHitTesting(false)
                }
            }
            .overlay(shape.fill(feedbackColour.opacity(feedback)).allowsHitTesting(false))
            // The system focus ring follows this shape.
            .contentShape([.interaction, .focusEffect], shape)
            .scaleEffect(configuration.isPressed && kind != .card ? 0.94 : 1)
            .opacity(isEnabled ? 1 : 0.35)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .background(HoverTracker(isHovered: $isHovered))
    }

    /// Takes the colour around it, except on the accent.
    @ViewBuilder
    private var label: some View {
        if kind == .prominent {
            configuration.label.foregroundStyle(theme.onAccent)
        } else {
            configuration.label
        }
    }

    private var fill: Color {
        switch kind {
        case .plain, .card: .clear
        case .selected: theme.selection
        case .control: theme.control
        case .prominent: theme.accentFill
        }
    }

    /// Light or dark against what it lies on: the text colour would not show on the yellow of the
    /// dark themes.
    private var feedbackColour: Color {
        kind == .prominent ? theme.onAccent : theme.textPrimary
    }

    private var feedback: Double {
        guard isEnabled else { return 0 }
        if configuration.isPressed { return 0.18 }
        return isHovered ? 0.1 : 0
    }
}

/// A button that is only a symbol. `label` is what VoiceOver reads and the tooltip shows.
struct IconButton: View {
    let symbol: String
    let label: String
    var kind = NotchButtonStyle.Kind.plain
    var size: CGFloat = 26
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Theme.Fonts.icon)
                .frame(width: size, height: size)
        }
        .buttonStyle(.notch(kind))
        .help(label)
        .accessibilityLabel(label)
    }
}

/// SwiftUI's `onHover` is not promised in a window that is not key, so this asks AppKit for
/// `activeAlways`.
struct HoverTracker: NSViewRepresentable {
    @Binding var isHovered: Bool

    func makeNSView(context: Context) -> TrackingView {
        TrackingView()
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.changed = { isHovered = $0 }
    }

    final class TrackingView: NSView {
        var changed: ((Bool) -> Void)?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        /// Behind the button, and never in the way of a click.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func mouseEntered(with event: NSEvent) { changed?(true) }
        override func mouseExited(with event: NSEvent) { changed?(false) }
    }
}

/// The edge of a capsule, filled between two outlines. Stroking one left spurs at both ends.
struct Ring: Shape {
    let width: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Capsule().path(in: rect)
        path.addPath(Capsule().path(in: rect.insetBy(dx: width, dy: width)))
        return path
    }
}
