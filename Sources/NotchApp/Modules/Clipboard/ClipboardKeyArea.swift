import AppKit
import SwiftUI

/// What the keyboard talks to while the cards have it. It takes the keyboard only from the search
/// field, lets every click through, and is not a field, so Escape still closes the surface.
struct ClipboardKeyArea: NSViewRepresentable {
    let module: ClipboardModule

    func makeNSView(context: Context) -> ClipboardKeyView {
        let view = ClipboardKeyView()
        view.module = module
        module.keyView = view
        return view
    }

    func updateNSView(_ view: ClipboardKeyView, context: Context) {
        view.rightToLeft = context.environment.layoutDirection == .rightToLeft
        module.keyView = view
    }
}

final class ClipboardKeyView: NSView {
    weak var module: ClipboardModule?
    var rightToLeft = false

    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func resignFirstResponder() -> Bool {
        module?.focusLost()
        return true
    }

    /// Its tab is going: the keyboard goes back, unless the next tab is already being typed into.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, let panel = window as? NotchPanel, panel.firstResponder === self {
            releaseKeyboard(of: panel)
        }
        super.viewWillMove(toWindow: newWindow)
    }

    /// Command-Delete, as in the Finder: a plain Delete meant for another app must delete nothing.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self, event.type == .keyDown, [51, 117].contains(event.keyCode),
            event.modifierFlags.intersection([.command, .option, .control, .shift]) == [.command]
        else { return super.performKeyEquivalent(with: event) }
        if !event.isARepeat { module?.deleteFocused() }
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
        case 36, 76:
            if !event.isARepeat { module.copyFocused() }
        default: super.keyDown(with: event)
        }
    }
}
