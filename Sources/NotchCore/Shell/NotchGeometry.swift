import CoreGraphics

/// The notch of one screen, or the stand-in pill on a screen without one.
public struct NotchGeometry: Equatable, Sendable {
    public let screenFrame: CGRect
    public let hasHardwareNotch: Bool
    public let notchSize: CGSize

    public init(
        screenFrame: CGRect, safeAreaTop: CGFloat,
        auxiliaryTopLeft: CGRect?, auxiliaryTopRight: CGRect?, menuBarHeight: CGFloat
    ) {
        self.screenFrame = screenFrame
        if safeAreaTop > 0, let left = auxiliaryTopLeft, let right = auxiliaryTopRight {
            hasHardwareNotch = true
            // Widths only, so the result does not depend on the display's origin.
            notchSize = CGSize(width: screenFrame.width - left.width - right.width, height: safeAreaTop)
        } else {
            hasHardwareNotch = false
            notchSize = CGSize(width: 160, height: max(menuBarHeight, 24))
        }
    }
}
