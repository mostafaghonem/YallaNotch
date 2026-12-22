import AppKit
import NotchCore

/// A control of the panel that takes the keyboard and is not a text view, such as a time field.
protocol PanelKeyboardInput: NSResponder {}

/// The borderless window over the menu bar. It never activates the app.
final class NotchPanel: NSPanel {
    /// True only while the surface is expanded. Even then, only text input takes key status.
    var allowsKey = false {
        didSet {
            guard !allowsKey else { return }
            releaseKeyboard()
        }
    }

    /// Says when typing starts and stops holding the surface open.
    var keyboardChanged: ((PresentationMachine.Event) -> Void)?

    /// Something in the panel is being typed into.
    var isEditing: Bool {
        firstResponder is NSTextView || firstResponder is PanelKeyboardInput
    }

    /// The input method has text that is not committed yet: Escape and Return are its own.
    var isComposing: Bool {
        (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
    }

    /// Ends the edit and keeps the keyboard, so that the next Escape still reaches the panel.
    func cancelEditing() {
        _ = makeFirstResponder(nil)
        keyboardChanged?(.editingCancelled)
    }

    /// Ends any edit and hands the keyboard back to the app the user is in.
    func releaseKeyboard() {
        _ = makeFirstResponder(nil)
        guard isKeyWindow else { return }
        // Refusing key status does not give it up. Ordering out does, and the panel comes straight back.
        orderOut(nil)
        orderFrontRegardless()
        keyboardChanged?(.keyboardLost)
    }

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    init(frame: CGRect) {
        super.init(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        isFloatingPanel = true
        // The user's app keeps the keyboard: only a view that needs typing makes the panel key.
        becomesKeyOnlyIfNeeded = true
        // After `isFloatingPanel`, which sets its own level.
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        // The app is never active, so hiding on deactivation would hide the panel for good.
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        // The app is never active, and its icon-only buttons still have to explain themselves.
        allowsToolTipsWhenApplicationIsInactive = true
        ignoresMouseEvents = true
    }

    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let accepted = super.makeFirstResponder(responder)
        if accepted { noteEditing() }
        return accepted
    }

    override func becomeKey() {
        super.becomeKey()
        noteEditing()
    }

    /// Such as by a click into another app. What was typed stays in its field; the edit ends.
    override func resignKey() {
        super.resignKey()
        _ = makeFirstResponder(nil)
        keyboardChanged?(.keyboardLost)
    }

    /// The app is never active, so nothing else may offer Command-V and its like to the menu.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        return isEditing && NSApp.mainMenu?.performKeyEquivalent(with: event) == true
    }

    private func noteEditing() {
        if isKeyWindow && isEditing { keyboardChanged?(.editingBegan) }
    }

    /// AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
