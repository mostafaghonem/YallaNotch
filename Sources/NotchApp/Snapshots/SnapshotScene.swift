#if DEBUG
import NotchCore
import SwiftUI

/// The real shell, put into one state on a fixed screen.
enum SnapshotScene {
    /// Tuesday 22 December 2026, 10:42, in the UTC calendar the renderer sets.
    static let date = Date(timeIntervalSince1970: 1_797_936_120)

    /// This MacBook's built-in display.
    static let notched = NotchGeometry(
        screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
        auxiliaryTopLeft: CGRect(x: 0, y: 924, width: 645.5, height: 32),
        auxiliaryTopRight: CGRect(x: 824.5, y: 924, width: 645.5, height: 32), menuBarHeight: 32)

    /// An external display without a notch.
    static let plain = NotchGeometry(
        screenFrame: CGRect(x: 1470, y: -124, width: 1920, height: 1080), safeAreaTop: 0,
        auxiliaryTopLeft: nil, auxiliaryTopRight: nil, menuBarHeight: 24)

    /// Fixture text in the language being rendered.
    static func text(_ english: String, _ arabic: String, _ context: ModuleContext) -> String {
        context.l10n.layoutDirection == .rightToLeft ? arabic : english
    }

    /// The open surface on `tab`, with `alert` in its top row. The first module should normally be Home.
    static func expanded(
        context: ModuleContext, modules: [any NotchModule], tab: ModuleID, geometry: NotchGeometry = notched,
        labelled: ModuleID? = nil, alert: NotchAlert? = nil
    ) -> AnyView {
        let (model, host) = surface(context, modules: modules, geometry: geometry)
        host.select(tab)
        model.alert = alert
        model.apply(.clicked)
        if let labelled { model.focusTab(labelled) }
        let size = model.layout.panelFrame.size
        let surface = SurfaceView(model: model, host: host).frame(width: size.width, height: size.height)
        return outliningCamera(surface, geometry: alert == nil ? nil : geometry)
    }

    /// The closed surface with the pill of `modules`, if any.
    static func closed(
        context: ModuleContext, modules: [any NotchModule] = [], alert: NotchAlert? = nil,
        geometry: NotchGeometry = notched
    ) -> AnyView {
        let (model, host) = surface(context, modules: modules, geometry: geometry)
        model.activePill = host.pill?.kind
        model.alert = alert
        // Wide enough for the widest alert.
        let surface = SurfaceView(model: model, host: host).frame(width: alert == nil ? 520 : 600, height: 64)
        return outliningCamera(surface, geometry: alert == nil ? nil : geometry)
    }

    /// The camera is as black as the strip: its outline shows what must stay clear of it.
    private static func outliningCamera(_ surface: some View, geometry: NotchGeometry?) -> AnyView {
        guard let geometry, geometry.hasHardwareNotch else { return AnyView(surface) }
        return AnyView(surface.overlay(alignment: .top) {
            UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                .frame(width: geometry.notchSize.width, height: geometry.notchSize.height)
        })
    }

    private static func surface(
        _ context: ModuleContext, modules: [any NotchModule], geometry: NotchGeometry
    ) -> (SurfaceModel, ModuleHost) {
        let host = ModuleHost(settings: context.settings, l10n: context.l10n)
        host.install(modules)
        let model = SurfaceModel(layout: SurfaceLayout(geometry: geometry), opensOnHover: true) {
            AlertView.needs(of: $0, l10n: context.l10n)
        }
        return (model, host)
    }
}
#endif
