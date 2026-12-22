import AppKit

/// The borderless window over the menu bar. It never activates the app.
final class NotchPanel: NSPanel {
    /// True only while the surface is expanded. Even then, only text input takes key status.
    var allowsKey = false {
        didSet {
            guard !allowsKey, isKeyWindow else { return }
            // Refusing key status does not give it up. Ordering out does, and the panel comes straight back.
            orderOut(nil)
            orderFrontRegardless()
        }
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

    /// AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
