import NotchCore
import SwiftUI

/// One display's surface. It fills the panel; the surface hangs from the top centre,
/// exactly on `SurfaceLayout.surfaceFrame(for:)`.
struct SurfaceView: View {
    let model: SurfaceModel
    let host: ModuleHost
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    #if DEBUG
    /// The two settings above cannot be written, so snapshots ask for them here.
    @Environment(\.forcedAccessibility) private var forced
    #endif

    var body: some View {
        let state = model.state
        // Closed, the surface is part of the camera housing, whatever the theme.
        let theme = self.theme(state == .expanded ? host.settings.theme : .black)
        // One alert can replace another, which changes the surface but not its state.
        let look = Look(
            state: state, alert: state == .alert ? model.alert?.id : nil,
            wing: state == .alert ? model.alertWing : nil)
        ZStack(alignment: .top) {
            surface(state, theme: theme)
                // Under Reduce Motion each look is a new view, so it cross-fades instead of morphing.
                .id(reduceMotion ? look : nil)
                .transition(.opacity)
            if state == .expanded {
                tabBar.transition(contentTransition)
                tabLabel.transition(.opacity)
            }
            alertStrip(state)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(animation(to: state), value: look)
        .foregroundStyle(theme.textPrimary)
        .environment(\.theme, theme)
        .environment(\.colorScheme, theme.colorScheme)
        .environment(\.locale, host.l10n.locale)
        .environment(\.layoutDirection, host.l10n.layoutDirection)
        .accessibilityAction(.escape) {
            // With no pointer to report that it left, say so, or the next hover is ignored.
            if model.isExpanded && model.cancelEditing?() != true { model.send([.escape, .pointerExited]) }
        }
    }

    private func theme(_ id: ThemeID) -> Theme {
        var increased = contrast == .increased
        var reduced = reduceTransparency
        #if DEBUG
        increased = increased || forced.increasedContrast
        reduced = reduced || forced.reducedTransparency
        #endif
        return Theme(id, increasedContrast: increased, reduceTransparency: reduced)
    }

    private func animation(to state: SurfaceState) -> Animation {
        if reduceMotion { return .easeInOut(duration: 0.2) }
        return state == .expanded
            ? .spring(response: 0.38, dampingFraction: 0.82)
            : .spring(response: 0.32, dampingFraction: 0.95)
    }

    /// Content arrives once the surface has mostly grown, and leaves before it shrinks.
    private var contentTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.12)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }

    private func surface(_ state: SurfaceState, theme: Theme) -> some View {
        let size = model.surfaceSize(for: state)
        let shape = outline(state, theme: theme)
        return Color.clear
            .modifier(SurfaceFill(shape: shape))
            // Grouped before the clip: without it, a mirrored symbol under the custom shape can lose its tint.
            .overlay(alignment: .top) { content(state).compositingGroup() }
            .clipShape(shape)
            .frame(width: size.width, height: size.height)
    }

    private func outline(_ state: SurfaceState, theme: Theme) -> NotchShape {
        let radius = Theme.Metrics.surfaceTopRadius
        return NotchShape(
            topRadius: state == .expanded ? radius.expanded : radius.closed,
            bottomRadius: state == .expanded ? theme.surfaceRadius : Theme.Metrics.closedBottomRadius)
    }

    /// Each state is laid out at its final size, so nothing reflows while the surface grows.
    @ViewBuilder
    private func content(_ state: SurfaceState) -> some View {
        let size = model.surfaceSize(for: state)
        let notch = model.layout.surfaceSize(for: .idle)
        switch state {
        case .idle:
            // Draws nothing. It is there for VoiceOver, which needs something to open.
            Color.clear
                .frame(width: size.width, height: size.height)
                .accessibilityElement()
                .accessibilityLabel(appName)
                .modifier(OpensSurface(hint: openHint, open: open))
        case .pill:
            if let pill = host.pill {
                PillView(pill: pill, notchWidth: notch.width, size: size)
                    .accessibilityElement(children: .combine)
                    .modifier(OpensSurface(hint: openHint, open: open))
                    .transition(contentTransition)
            }
        case .alert:
            // `alertStrip` draws it.
            EmptyView()
        case .expanded:
            ExpandedView(host: host, model: model, notchSize: notch, size: size)
                .transition(contentTransition)
        }
    }

    /// The alert, closed or in the open panel's top row. It lies over the surface rather than in
    /// it, so that it stays where it is while the panel opens or closes under it, and fades without
    /// moving anything.
    private func alertStrip(_ state: SurfaceState) -> some View {
        let surface = model.surfaceSize(for: state)
        let shown = state == .alert || state == .expanded ? model.alert : nil
        return ZStack(alignment: .top) {
            if let alert = shown {
                strip(alert, isOpen: state == .expanded)
                    // Another alert fades in; a change of the same one is made in place, but for a
                    // change of width under Reduce Motion, which cross-fades.
                    .id(StripLook(alert: alert.id, wing: reduceMotion ? model.alertWing : nil))
                    .transition(contentTransition)
            }
        }
        // `look` does not change while the panel is open.
        .animation(.easeOut(duration: 0.2), value: shown?.id)
        // Cut to the surface, so that nothing shows over the menu bar while it grows or shrinks.
        // After the animation above: the frame moves with the surface.
        .frame(width: surface.width, height: surface.height, alignment: .top)
        .clipShape(outline(state, theme: theme(state == .expanded ? host.settings.theme : .black)))
        // This layer covers the whole surface: it must never stand between the mouse and the tab.
        // Closed, the mouse is `HitRegion`'s business.
        .allowsHitTesting(state == .expanded && model.alert?.takesClickInOpenPanel == true)
    }

    private func strip(_ alert: NotchAlert, isOpen: Bool) -> some View {
        let size = model.surfaceSize(for: .alert)
        let takesClick = isOpen && alert.takesClickInOpenPanel
        // Closed, a press on an alert that takes clicks does that instead of opening.
        let hint = isOpen || alert.handlesClick ? "" : openHint
        return AlertView(
            alert: alert, hasHardwareNotch: model.layout.hasHardwareNotch,
            notchWidth: model.layout.surfaceSize(for: .idle).width, size: size,
            fitsOneLine: model.alertFitsOneLine)
            // Grouped before the clip: without it, a mirrored symbol under the custom shape can lose its tint.
            .compositingGroup()
            .modifier(AlertActs(
                isButton: !isOpen || takesClick, hint: hint,
                action: isOpen ? model.clickOpenAlert : open))
            // Closed, the mouse is `HitRegion`'s business. A button never takes the keyboard.
            .overlay {
                if takesClick {
                    Button(action: model.pressOpenAlert) {
                        Color.clear.frame(width: size.width, height: size.height)
                    }
                    .buttonStyle(.notch)
                    .focusable(false)
                    // VoiceOver presses the alert itself.
                    .accessibilityHidden(true)
                }
            }
    }

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ""
    }

    private var openHint: String {
        host.l10n("surface.open", table: "Shell")
    }

    private func open() {
        model.send(.clicked)
    }

    /// The name of the tab under the pointer or with keyboard focus. It takes no clicks, and
    /// VoiceOver already reads the name on the tab. It fades and never moves.
    private var tabLabel: some View {
        let modules = host.tabModules
        let shown = model.tabLabel.shown
        let isRightToLeft = host.l10n.layoutDirection == .rightToLeft
        return ZStack {
            if let index = modules.firstIndex(where: { $0.id == shown }), let tab = modules[index].tab {
                TabLabelPosition(
                    layout: model.layout, index: index, tabs: modules.count, isRightToLeft: isRightToLeft
                ) {
                    Text(host.l10n(tab.titleKey, table: tab.table))
                        .font(Theme.Fonts.detailEmphasis)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .modifier(SurfaceFill(shape: Capsule()))
                        .environment(\.layoutDirection, host.l10n.layoutDirection)
                }
                // The position is worked out in screen coordinates, which nothing mirrors.
                .environment(\.layoutDirection, .leftToRight)
                .id(shown)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: shown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Drawn so that the tab bar's part of the hit region is never invisible.
    private var tabBar: some View {
        let layout = model.layout
        let frame = layout.tabBarFrame(tabs: host.tabModules.count)
        return TabBar(host: host, hovered: model.hoverTab, focused: model.focusTab)
            .frame(width: frame.width, height: frame.height)
            .modifier(SurfaceFill(shape: Capsule()))
            .padding(.top, layout.surfaceFrame(for: .expanded).maxY - frame.maxY)
    }
}

/// What makes the surface look as it does, to animate between.
private struct Look: Hashable {
    let state: SurfaceState
    let alert: NotchAlert.ID?
    let wing: CGFloat?
}

/// What makes the alert strip a new view, to cross-fade.
private struct StripLook: Hashable {
    let alert: NotchAlert.ID
    let wing: CGFloat?
}

/// Puts the one view where `SurfaceLayout.tabLabelFrame` says, in a view that fills the panel.
private struct TabLabelPosition: Layout {
    let layout: SurfaceLayout
    let index: Int
    let tabs: Int
    let isRightToLeft: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        guard let label = subviews.first else { return }
        let frame = layout.tabLabelFrame(
            size: label.sizeThatFits(.unspecified), index: index, of: tabs, isRightToLeft: isRightToLeft)
        let panel = layout.panelFrame
        label.place(
            at: CGPoint(x: bounds.minX + frame.minX - panel.minX, y: bounds.minY + panel.maxY - frame.maxY),
            proposal: ProposedViewSize(frame.size))
    }
}

/// Makes a closed surface one button to VoiceOver. The mouse is not its business: `HitRegion`
/// decides what a click does.
private struct OpensSurface: ViewModifier {
    let hint: String
    let open: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(hint)
            .accessibilityAction { open() }
    }
}

/// What an alert is to VoiceOver: a button only when there is something to do with it. One view
/// either way, so that the panel opening does not make it anew.
private struct AlertActs: ViewModifier {
    let isButton: Bool
    let hint: String
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityAddTraits(isButton ? .isButton : [])
            .accessibilityHint(hint)
            .accessibilityAction { action() }
            .accessibilityRespondsToUserInteraction(isButton)
    }
}

/// The theme's material behind a shape of the surface.
private struct SurfaceFill<Outline: Shape>: ViewModifier {
    let shape: Outline
    @Environment(\.theme) private var theme
    #if DEBUG
    /// Snapshots cannot capture glass: the whole image comes out blank.
    @Environment(\.standsInForGlass) private var standsInForGlass
    #endif

    func body(content: Content) -> some View {
        #if DEBUG
        if theme.isGlass && standsInForGlass {
            tinted(content)
        } else {
            material(content)
        }
        #else
        material(content)
        #endif
    }

    /// The tint is a layer of our own, not the material's `tint`, so its strength is known and
    /// the contrast tests can count on it.
    private func tinted(_ content: Content) -> some View {
        content.background(theme.surface.opacity(theme.surfaceOpacity), in: shape)
    }

    @ViewBuilder
    private func material(_ content: Content) -> some View {
        if theme.isGlass {
            tinted(content).glassEffect(.regular, in: shape)
        } else {
            tinted(content)
        }
    }
}

#if DEBUG
/// Accessibility settings that snapshots switch on by hand.
struct ForcedAccessibility {
    var increasedContrast = false
    var reducedTransparency = false
}

extension EnvironmentValues {
    @Entry var standsInForGlass = false
    @Entry var forcedAccessibility = ForcedAccessibility()
}
#endif
