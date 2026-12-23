import AppKit
import SwiftUI

/// What the keyboard talks to while the tray has it: one view for the whole row, because the row
/// makes its items' views only as they scroll in. It takes the keyboard only after a click on an
/// item, lets every click through, and is not a field, so Escape still closes the surface.
struct TrayKeyArea: NSViewRepresentable {
    let module: TrayModule

    func makeNSView(context: Context) -> TrayKeyView {
        let view = TrayKeyView()
        view.module = module
        module.keyView = view
        return view
    }

    func updateNSView(_ view: TrayKeyView, context: Context) {
        view.rightToLeft = context.environment.layoutDirection == .rightToLeft
        module.keyView = view
    }
}

final class TrayKeyView: NSView {
    weak var module: TrayModule?
    var rightToLeft = false

    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func resignFirstResponder() -> Bool {
        module?.focus(nil)
        return true
    }

    /// Its tab is going: the keyboard goes back, unless the next tab is already being typed into.
    /// Later, as this comes in the middle of a view update.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, let panel = window as? NotchPanel {
            Task {
                guard !panel.isEditing else { return }
                panel.releaseKeyboard()
            }
        }
        super.viewWillMove(toWindow: newWindow)
    }

    /// Command-Delete, as in the Finder: a plain Delete meant for another app must not take a file off the tray.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self, event.type == .keyDown, [51, 117].contains(event.keyCode),
            event.modifierFlags.intersection([.command, .option, .control, .shift]) == [.command]
        else { return super.performKeyEquivalent(with: event) }
        if !event.isARepeat { module?.removeFocused() }
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard let module, event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else {
            super.keyDown(with: event)
            return
        }
        // By key code, so that no layout changes them. Arrows run the way the row does.
        switch event.keyCode {
        case 48: module.moveFocus(backwards: event.modifierFlags.contains(.shift))
        case 123: module.moveFocus(backwards: !rightToLeft)
        case 124: module.moveFocus(backwards: rightToLeft)
        // A held key opens one menu.
        case 36, 76:
            if !event.isARepeat { module.showFocusedMenu() }
        default: super.keyDown(with: event)
        }
    }
}
