import AppKit
import SwiftUI

/// One entry of an item's context menu.
struct TrayAction {
    let title: String
    var isEnabled = true
    let perform: () -> Void
}

/// Offers a copy and nothing else, so that a drop in Finder or the Trash cannot remove the
/// original. Owned by the module, so the end of a drag is heard even when the item's view has gone.
final class TrayDragSource: NSObject, NSDraggingSource {
    private let ended: () -> Void

    init(ended: @escaping () -> Void) {
        self.ended = ended
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    /// Command would otherwise turn the copy into a move.
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        ended()
    }
}

/// The mouse on one item: hover, drag out and the context menu. AppKit, because SwiftUI cannot
/// limit a drag to copying, and the panel's right click would take SwiftUI's menu.
struct TrayItemHandle: NSViewRepresentable {
    let module: TrayModule
    /// Nil for an item whose file is not there: it cannot be dragged.
    let path: String?
    let image: NSImage?
    let toolTip: String
    let actions: [TrayAction]
    let hovered: (Bool) -> Void
    let clicked: () -> Void
    /// The keyboard is on this item, so its menu is the one Return opens.
    let isFocused: Bool

    func makeNSView(context: Context) -> TrayHandleView {
        TrayHandleView()
    }

    func updateNSView(_ view: TrayHandleView, context: Context) {
        view.module = module
        view.path = path
        view.image = image
        view.toolTip = toolTip
        view.actions = actions
        view.hovered = hovered
        view.clicked = clicked
        if isFocused { module.focusedHandle = view }
        view.rightToLeft = context.environment.layoutDirection == .rightToLeft
    }
}

final class TrayHandleView: NSView {
    weak var module: TrayModule?
    var path: String?
    var image: NSImage?
    var actions: [TrayAction] = []
    var hovered: ((Bool) -> Void)?
    var clicked: (() -> Void)?
    var rightToLeft = false
    private var mouseDownEvent: NSEvent?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered?(true) }
    override func mouseExited(with event: NSEvent) { hovered?(false) }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
        } else {
            mouseDownEvent = event
        }
    }

    /// A click only: not the end of a drag, also of a missing file's item, which cannot be dragged.
    override func mouseUp(with event: NSEvent) {
        if let down = mouseDownEvent, !hasMoved(from: down, to: event),
            bounds.contains(convert(event.locationInWindow, from: nil))
        {
            clicked?()
        }
        mouseDownEvent = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = mouseDownEvent, let path, let module else { return }
        let start = down.locationInWindow
        guard hasMoved(from: down, to: event) else { return }
        mouseDownEvent = nil

        let item = NSDraggingItem(pasteboardWriter: URL(fileURLWithPath: path) as NSURL)
        let side = TrayTabView.thumbnailSide
        let point = convert(start, from: nil)
        item.setDraggingFrame(
            NSRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side),
            contents: image ?? NSWorkspace.shared.icon(forFile: path))
        module.dragOutBegan()
        beginDraggingSession(with: [item], event: down, source: module.dragSource)
    }

    /// Far enough to be a drag.
    private func hasMoved(from down: NSEvent, to event: NSEvent) -> Bool {
        let start = down.locationInWindow
        return hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3
    }

    override func rightMouseDown(with event: NSEvent) {
        NSMenu.popUpContextMenu(contextMenu(), with: event, for: self)
    }

    /// The same menu, asked for by the keyboard: it hangs from the middle of the item.
    func showMenu() {
        contextMenu().popUp(positioning: nil, at: NSPoint(x: bounds.midX, y: bounds.midY), in: self)
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.userInterfaceLayoutDirection = rightToLeft ? .rightToLeft : .leftToRight
        for (index, action) in actions.enumerated() {
            let item = menu.addItem(withTitle: action.title, action: #selector(choose), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.isEnabled = action.isEnabled
        }
        return menu
    }

    @objc private func choose(_ item: NSMenuItem) {
        guard actions.indices.contains(item.tag) else { return }
        actions[item.tag].perform()
    }
}

/// Marks the AirDrop target for the drop surface, which asks it where it is.
struct TrayAirDropArea: NSViewRepresentable {
    let module: TrayModule

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughView()
        module.airDropArea = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        module.airDropArea = view
    }

    private final class PassThroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
