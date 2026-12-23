import AppKit
import NotchCore
import SwiftUI

/// The panel, model and pointer state of one display.
final class PanelController {
    let geometry: NotchGeometry
    let model: SurfaceModel
    let panel: NotchPanel
    var router = PointerRouter()
    private let modules: ModuleHost
    private let trackingForwarder = TrackingForwarder()

    init(
        geometry: NotchGeometry, host modules: ModuleHost, opensOnHover: Bool,
        pointerMoved: @escaping () -> Void, showMenu: @escaping (NSEvent, NSView) -> Void
    ) {
        self.geometry = geometry
        self.modules = modules
        let layout = SurfaceLayout(geometry: geometry)
        model = SurfaceModel(layout: layout, opensOnHover: opensOnHover) {
            AlertView.needs(of: $0, l10n: modules.l10n)
        }
        panel = NotchPanel(frame: layout.panelFrame)

        let host = SurfaceHostingView(rootView: SurfaceView(model: model, host: modules))
        // The notch inset must not shift the content, and SwiftUI must not resize the panel.
        host.safeAreaRegions = []
        host.sizingOptions = []
        host.showMenu = showMenu
        trackingForwarder.pointerMoved = pointerMoved
        // While the panel takes the mouse, the global monitor hears nothing over it.
        host.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: trackingForwarder))
        panel.contentView = host
        panel.keyboardChanged = { [weak model] in model?.apply($0) }
        model.cancelEditing = { [weak panel] in
            guard let panel, panel.isEditing else { return false }
            panel.cancelEditing()
            return true
        }
        panel.setFrame(layout.panelFrame, display: true)
        panel.orderFrontRegardless()
    }

    /// What Escape closes inside the tab on screen, before the surface.
    var tabEscapeAction: (() -> Void)? {
        modules.tabModules.first { $0.id == modules.currentTab }?.escapeAction
    }

    var hitRegion: HitRegion {
        model.hitRegion(tabs: modules.tabModules.count)
    }

    func setIgnoresMouse(_ ignores: Bool) {
        guard panel.ignoresMouseEvents != ignores else { return }
        panel.ignoresMouseEvents = ignores
        #if DEBUG
        shellLog.debug("panel \(self.panel.windowNumber) ignoresMouseEvents=\(ignores)")
        #endif
    }

    func close() {
        panel.releaseKeyboard()
        panel.keyboardChanged = nil
        model.invalidate()
        trackingForwarder.pointerMoved = nil
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
    }
}

private final class SurfaceHostingView: NSHostingView<SurfaceView> {
    var showMenu: ((NSEvent, NSView) -> Void)?

    /// The panel is usually not key, and the first click must still reach a control.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// `NSHostingView` answers true for its whole area, which would let any click take the keyboard.
    /// SwiftUI's text inputs are AppKit views of their own and still answer true.
    override var needsPanelToBecomeKey: Bool { false }

    override func rightMouseDown(with event: NSEvent) {
        showMenu?(event, self)
    }
}

private final class TrackingForwarder: NSResponder {
    var pointerMoved: (() -> Void)?

    override func mouseEntered(with event: NSEvent) { pointerMoved?() }
    override func mouseMoved(with event: NSEvent) { pointerMoved?() }
    override func mouseExited(with event: NSEvent) { pointerMoved?() }
}
