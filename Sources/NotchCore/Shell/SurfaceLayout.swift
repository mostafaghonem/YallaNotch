import CoreGraphics

public enum SurfaceState: Equatable, Sendable {
    case idle, pill, alert, expanded
}

/// Frames of everything drawn around the notch, in AppKit screen coordinates (y grows upward).
public struct SurfaceLayout: Equatable, Sendable {
    private let geometry: NotchGeometry

    public init(geometry: NotchGeometry) {
        self.geometry = geometry
    }

    /// False when the middle of the closed surface is screen like the rest of it.
    public var hasHardwareNotch: Bool {
        geometry.hasHardwareNotch
    }

    public func surfaceSize(for state: SurfaceState) -> CGSize {
        let notch = geometry.notchSize
        return switch state {
        case .idle: CGSize(width: capped(notch.width), height: notch.height)
        case .pill: CGSize(width: capped(notch.width + 2 * 44), height: notch.height)
        case .alert: CGSize(width: capped(notch.width + 2 * 120), height: notch.height)
        case .expanded: CGSize(width: capped(680), height: notch.height + 156)
        }
    }

    public func surfaceFrame(for state: SurfaceState) -> CGRect {
        topCentred(surfaceSize(for: state))
    }

    public var tabBarFrame: CGRect {
        let size = CGSize(width: capped(320), height: 34)
        return CGRect(
            x: geometry.screenFrame.midX - size.width / 2,
            y: surfaceFrame(for: .expanded).minY - 8 - size.height,
            width: size.width, height: size.height)
    }

    public var panelFrame: CGRect {
        topCentred(CGSize(width: capped(760), height: surfaceSize(for: .expanded).height + 90))
    }

    public func hitRegion(for state: SurfaceState) -> HitRegion {
        let surface = surfaceFrame(for: state)
        // One point above the screen, so the topmost pointer position counts.
        let top = geometry.screenFrame.maxY + 1
        guard state == .expanded else {
            return HitRegion(rects: [rect(surface, outset: 0, top: top)])
        }
        return HitRegion(rects: [
            rect(surface, outset: 10, top: top),
            // Reaching up to the surface bridges the gap between the two.
            rect(tabBarFrame, outset: 10, top: surface.minY),
        ])
    }

    private func capped(_ width: CGFloat) -> CGFloat {
        min(width, geometry.screenFrame.width - 32)
    }

    private func topCentred(_ size: CGSize) -> CGRect {
        CGRect(
            x: geometry.screenFrame.midX - size.width / 2,
            y: geometry.screenFrame.maxY - size.height,
            width: size.width, height: size.height)
    }

    /// `frame` widened by `outset` on the sides and bottom, reaching up to `top`.
    private func rect(_ frame: CGRect, outset: CGFloat, top: CGFloat) -> CGRect {
        CGRect(
            x: frame.minX - outset, y: frame.minY - outset,
            width: frame.width + 2 * outset, height: top - (frame.minY - outset))
    }
}
