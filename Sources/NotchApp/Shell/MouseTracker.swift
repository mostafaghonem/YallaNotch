import AppKit
import NotchCore

/// The one set of mouse and Escape monitors for all panels. It feeds each panel's `PointerRouter`
/// and applies the result. Neither monitor needs Accessibility or Input Monitoring permission.
final class MouseTracker {
    private let surfaces: () -> [PanelController]
    private let acceptsFileDrags: () -> Bool
    private var monitors: [Any] = []
    private var dragDetector = FileDragDetector(changeCount: NSPasteboard(name: .drag).changeCount)
    private var isSyncing = false
    private var needsSync = false

    /// Files, and the promises of files that Mail and some others drag instead.
    private static let fileDragTypes = Set(
        [NSPasteboard.PasteboardType.fileURL]
            + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })

    private static let mouseEvents: NSEvent.EventTypeMask = [
        .mouseMoved, .leftMouseDragged, .rightMouseDragged, .leftMouseDown, .rightMouseDown, .leftMouseUp,
    ]

    init(surfaces: @escaping () -> [PanelController], acceptsFileDrags: @escaping () -> Bool) {
        self.surfaces = surfaces
        self.acceptsFileDrags = acceptsFileDrags
    }

    func start() {
        guard monitors.isEmpty else { return }
        // AppKit calls event monitors on the main thread, so `assumeIsolated` holds in all three.
        let global = NSEvent.addGlobalMonitorForEvents(matching: Self.mouseEvents) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: Self.mouseEvents) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            // Passed on, so controls in the panel get the click too.
            return event
        }
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = MainActor.assumeIsolated { self?.handleEscape(event) ?? false }
            return handled ? nil : event
        }
        monitors = [global, local, keys].compactMap { $0 }
        sync()
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    /// Routes the pointer to every panel again. Call whenever a hit region may have changed.
    func sync() {
        sync(click: nil)
    }

    private func sync(click: CGPoint?) {
        // Events sent from here change regions, which asks for another pass after this one.
        guard !isSyncing else {
            needsSync = true
            return
        }
        isSyncing = true
        defer { isSyncing = false }

        var click = click
        repeat {
            // A click is routed where it happened. One more pass records the live pointer location,
            // so that the next sample does not look like a move.
            needsSync = click != nil
            // The primary button only. Without it there is no drag, so the pasteboard is left alone.
            let isButtonDown = NSEvent.pressedMouseButtons & 1 != 0
            let isFileDrag = isButtonDown && acceptsFileDrags() && isDraggingFiles()
            let sample = PointerRouter.Sample(
                location: click ?? NSEvent.mouseLocation,
                isButtonDown: isButtonDown, isFileDrag: isFileDrag, isClick: click != nil)
            click = nil
            for surface in surfaces() {
                let output = surface.router.route(sample, region: surface.hitRegion)
                surface.setIgnoresMouse(output.ignoresMouse)
                if !output.events.isEmpty { surface.model.send(output.events) }
            }
        } while needsSync
    }

    private func isDraggingFiles() -> Bool {
        let pasteboard = NSPasteboard(name: .drag)
        return dragDetector.isFileDrag(changeCount: pasteboard.changeCount, isButtonDown: true) {
            pasteboard.types?.contains(where: Self.fileDragTypes.contains) ?? false
        }
    }

    private func handle(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            releaseKeyboardForClick(outsideAt: location(of: event))
        }
        guard event.type == .leftMouseDown else {
            sync()
            return
        }
        dragDetector.mouseDown(changeCount: NSPasteboard(name: .drag).changeCount)
        // Where the click was, not where the pointer is by now. Without a window it is in screen coordinates.
        sync(click: location(of: event))
    }

    private func location(of event: NSEvent) -> CGPoint {
        event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
    }

    /// A click elsewhere ends the edit. AppKit takes the keyboard away by itself when another window
    /// takes it; this is for a click that no window does. Input method windows are left alone
    /// while composing.
    private func releaseKeyboardForClick(outsideAt location: CGPoint) {
        for surface in surfaces()
        where surface.panel.isKeyWindow && !surface.panel.isComposing && !surface.hitRegion.contains(location) {
            surface.panel.releaseKeyboard()
        }
    }

    private func handleEscape(_ event: NSEvent) -> Bool {
        let escapeKeyCode: UInt16 = 53
        guard event.keyCode == escapeKeyCode,
            let surface = surfaces().first(where: { $0.panel === event.window && $0.model.isExpanded })
        else { return false }
        let inTab = surface.tabEscapeAction
        switch EscapeKey.action(
            isEditing: surface.panel.isEditing, isRepeat: event.isARepeat, isTabHoldingIt: inTab != nil) {
        case .passToField: return false
        case .closeInTab: inTab?()
        case .closeSurface: surface.model.send(.escape)
        case .ignore: break
        }
        return true
    }
}
