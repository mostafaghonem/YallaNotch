import NotchCore
import SwiftUI

/// The length as a row of ticks with a marker under it, set by dragging, clicking or the arrow keys.
/// Like a transport bar it reads left to right in every language; its numbers follow the locale.
struct TimerRulerView: View {
    let module: TimerModule
    /// What the marker shows: the length, or the time left of a timer under way.
    let seconds: TimeInterval
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    #if DEBUG
    @Environment(\.forcedAccessibility) private var forced
    #endif
    @State private var drag: TimerRulerDrag?

    /// Room at each end for half of the last number.
    private static let inset: CGFloat = 12
    private static let tickBottom: CGFloat = 42
    private static let marker = CGSize(width: 11, height: 8)

    private var engine: TimerEngine { module.engine }
    private var isEditable: Bool { engine.status == .idle }
    /// Held for the whole of a drag, so that nothing moves under the pointer.
    private var ruler: TimerRuler { drag?.ruler ?? TimerRuler(lengthSeconds: engine.length) }

    var body: some View {
        GeometryReader { area in
            let width = area.size.width
            ZStack(alignment: .topLeading) {
                ticks
                Triangle()
                    .fill(theme.tint(.orange))
                    .frame(width: Self.marker.width, height: Self.marker.height)
                    .offset(
                        x: position(ruler.place(ofSeconds: seconds), in: width) - Self.marker.width / 2,
                        y: Self.tickBottom + 4)
                    .animation(markerAnimation, value: seconds)
            }
            .contentShape(Rectangle())
            .gesture(dragging(width: width), isEnabled: isEditable)
        }
        .frame(height: Self.tickBottom + 4 + Self.marker.height)
        // Not by a click, which never takes the keyboard.
        .focusable(isEditable, interactions: .activate)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .downArrow, .upArrow], phases: [.down, .repeat]) { press in
            guard isEditable else { return .ignored }
            let step = press.modifiers.contains(.shift) ? 5 : 1
            change(by: press.key == .rightArrow || press.key == .upArrow ? step : -step)
            return .handled
        }
        // After the gesture, so that its places are not mirrored either.
        .environment(\.layoutDirection, .leftToRight)
        // A drag that loses the ruler may never be told that it ended.
        .onChange(of: isEditable) { endDrag() }
        .onDisappear(perform: endDrag)
        .accessibilityElement()
        .accessibilityLabel(module.text(isEditable ? "time.duration" : "time.remaining"))
        .accessibilityValue(TimerText.spoken(Int(seconds.rounded(.up)), locale: locale))
        .modifier(Adjustable(isOn: isEditable, step: change))
    }

    private var ticks: some View {
        Canvas { context, size in
            let lit = theme.tint(.orange)
            let dim = lit.opacity(isIncreasedContrast ? 0.6 : 0.3)
            for tick in ruler.ticks {
                let isLit = Double(tick.minute * 60) <= seconds + 0.5
                let x = position(tick.place, in: size.width)
                let height: CGFloat = tick.isMajor ? 22 : 13
                let thickness: CGFloat = tick.isMajor ? 2.5 : 1.5
                let line = CGRect(
                    x: x - thickness / 2, y: Self.tickBottom - height, width: thickness, height: height)
                context.fill(Capsule().path(in: line), with: .color(isLit ? lit : dim))
                if tick.isMajor && tick.minute > 0 {
                    // Dimmed by the text colour and not by opacity: a number must stay readable.
                    let number = Text(tick.minute, format: .number.locale(locale))
                        .font(Theme.Fonts.detailEmphasis.monospacedDigit())
                        .foregroundStyle(isLit ? lit : theme.textSecondary)
                    context.draw(number, at: CGPoint(x: x, y: 8))
                }
            }
        }
    }

    private var isIncreasedContrast: Bool {
        #if DEBUG
        if forced.increasedContrast { return true }
        #endif
        return contrast == .increased
    }

    private var markerAnimation: Animation? {
        if reduceMotion { return nil }
        // Under way it moves once a second, without a stop between.
        return isEditable ? .easeOut(duration: 0.1) : .linear(duration: 1)
    }

    private func position(_ place: Double, in width: CGFloat) -> CGFloat {
        Self.inset + place * (width - 2 * Self.inset)
    }

    private func dragging(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard let limits = engine.lengthLimits, width > 2 * Self.inset else { return }
                let current = drag ?? TimerRulerDrag(lengthSeconds: engine.length, limits: limits)
                if drag == nil {
                    drag = current
                    // The pointer may leave the panel while it drags.
                    module.context.setPinned(true)
                }
                let minutes = current.minutes(at: (value.location.x - Self.inset) / (width - 2 * Self.inset))
                module.perform { engine, _ in engine.setLength(minutes: minutes) }
            }
            .onEnded { _ in endDrag() }
    }

    private func endDrag() {
        guard drag != nil else { return }
        drag = nil
        module.context.setPinned(false)
    }

    private func change(by minutes: Int) {
        module.perform { engine, _ in engine.setLength(minutes: engine.length / 60 + minutes) }
    }
}

/// Points up, at the ticks.
private struct Triangle: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// VoiceOver changes a value a step at a time, where it can be changed.
struct Adjustable: ViewModifier {
    let isOn: Bool
    let step: (Int) -> Void

    func body(content: Content) -> some View {
        if isOn {
            content.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }
        } else {
            content
        }
    }
}
