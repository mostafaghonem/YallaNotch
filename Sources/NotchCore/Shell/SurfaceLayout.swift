import CoreGraphics

public enum SurfaceState: Equatable, Sendable {
    case idle, pill, alert, expanded
}

/// What each side of an alert needs, from the outer edge of the strip to the camera or, without
/// one, to the middle: its content and the room around it.
public struct AlertNeeds: Equatable, Sendable {
    public let leading: CGFloat
    public let trailing: CGFloat

    public init(leading: CGFloat, trailing: CGFloat) {
        self.leading = leading
        self.trailing = trailing
    }
}

/// Frames of everything drawn around the notch, in AppKit screen coordinates (y grows upward).
public struct SurfaceLayout: Equatable, Sendable {
    /// What a tab view fills. The surface's visible edges are 2 points outside it.
    public static let contentSize = CGSize(width: 828, height: 160)
    /// The content, and the flare of the surface's sides.
    private static let expandedWidth = contentSize.width + 32
    /// Under the notch: the content, and the room around it.
    private static let expandedDepth = contentSize.height + 24
    /// How wide each side of an alert may be, beside the camera. The two are equal, so that the
    /// strip stays centred on it.
    public static let alertWings: ClosedRange<CGFloat> = 120...190

    private let geometry: NotchGeometry

    public init(geometry: NotchGeometry) {
        self.geometry = geometry
    }

    /// False when the middle of the closed surface is screen like the rest of it.
    public var hasHardwareNotch: Bool {
        geometry.hasHardwareNotch
    }

    /// The wing that holds an alert with these needs: as wide as the longer side beside a camera,
    /// and without one so wide that the strip is as wide as the two sides together.
    public func alertWing(for needs: AlertNeeds) -> CGFloat {
        let wing = hasHardwareNotch
            ? max(needs.leading, needs.trailing)
            : (needs.leading + needs.trailing - geometry.notchSize.width) / 2
        return min(max(wing.rounded(.up), Self.alertWings.lowerBound), Self.alertWings.upperBound)
    }

    /// In the open panel an alert stands in the top row, over the middle of it, at the size of the
    /// closed strip. True when the row's accessories, `width` wide and starting `inset` from its
    /// leading end, would touch it. The row is as wide as the content, whatever the screen.
    public func headerAccessoriesGiveWay(width: CGFloat, inset: CGFloat, alertWing: CGFloat) -> Bool {
        // The strip's corners flare out to its very edge, so it takes some air.
        let air: CGFloat = 8
        let strip = surfaceSize(for: .alert, alertWing: alertWing).width
        return width > 0 && inset + width + air > (Self.contentSize.width - strip) / 2
    }

    /// False when even the widest strip this screen takes has no room for both sides.
    public func alertFitsOneLine(_ needs: AlertNeeds) -> Bool {
        let width = surfaceSize(for: .alert, alertWing: Self.alertWings.upperBound).width
        return hasHardwareNotch
            ? max(needs.leading, needs.trailing) <= (width - geometry.notchSize.width) / 2
            : needs.leading + needs.trailing <= width
    }

    /// `alertWing` is the width of each side of an alert, and matters to no other state.
    public func surfaceSize(for state: SurfaceState, alertWing: CGFloat = alertWings.lowerBound) -> CGSize {
        let notch = geometry.notchSize
        return switch state {
        case .idle: CGSize(width: capped(notch.width), height: notch.height)
        case .pill: CGSize(width: capped(notch.width + 2 * 44), height: notch.height)
        case .alert: CGSize(width: capped(notch.width + 2 * alertWing), height: notch.height)
        case .expanded: CGSize(width: capped(Self.expandedWidth), height: notch.height + Self.expandedDepth)
        }
    }

    public func surfaceFrame(for state: SurfaceState, alertWing: CGFloat = alertWings.lowerBound) -> CGRect {
        topCentred(surfaceSize(for: state, alertWing: alertWing))
    }

    /// The tab bar at its full width.
    public var tabBarFrame: CGRect {
        tabBarFrame(tabs: nil)
    }

    /// As wide as `tabs` of 50 points need, 2 apart with 5 at each end, up to the full width.
    /// Nil gives the full width.
    public func tabBarFrame(tabs: Int?) -> CGRect {
        let full: CGFloat = 500
        let size = CGSize(width: capped(min(full, tabs.map { CGFloat(52 * $0 + 8) } ?? full)), height: 34)
        return CGRect(
            x: geometry.screenFrame.midX - size.width / 2,
            y: surfaceFrame(for: .expanded).minY - 8 - size.height,
            width: size.width, height: size.height)
    }

    /// The button of the tab at `index` in the bar, which counts from the leading end.
    public func tabFrame(_ index: Int, of tabs: Int, isRightToLeft: Bool) -> CGRect {
        let bar = tabBarFrame(tabs: tabs)
        let width = min(50, (bar.width - 10 - 2 * CGFloat(tabs - 1)) / CGFloat(tabs))
        let column = CGFloat(isRightToLeft ? tabs - 1 - index : index)
        return CGRect(x: bar.minX + 5 + column * (width + 2), y: bar.minY + 3, width: width, height: 28)
    }

    /// Where the name of the tab at `index` shows: centred under it, moved only as far as keeps it
    /// inside the panel's window. More than the hit region's 10 points below the bar, so that it
    /// blocks no click.
    public func tabLabelFrame(size: CGSize, index: Int, of tabs: Int, isRightToLeft: Bool) -> CGRect {
        let window = panelFrame.insetBy(dx: 4, dy: 0)
        let width = min(size.width, window.width)
        let centred = tabFrame(index, of: tabs, isRightToLeft: isRightToLeft).midX - width / 2
        return CGRect(
            x: min(max(centred, window.minX), window.maxX - width),
            y: tabBarFrame(tabs: tabs).minY - 12 - size.height,
            width: width, height: size.height)
    }

    public var panelFrame: CGRect {
        topCentred(CGSize(width: capped(Self.expandedWidth + 80), height: surfaceSize(for: .expanded).height + 90))
    }

    public func hitRegion(
        for state: SurfaceState, tabs: Int? = nil, alertWing: CGFloat = alertWings.lowerBound
    ) -> HitRegion {
        let surface = surfaceFrame(for: state, alertWing: alertWing)
        // One point above the screen, so the topmost pointer position counts.
        let top = geometry.screenFrame.maxY + 1
        guard state == .expanded else {
            return HitRegion(rects: [rect(surface, outset: 0, top: top)])
        }
        return HitRegion(rects: [
            rect(surface, outset: 10, top: top),
            // Reaching up to the surface bridges the gap between the two.
            rect(tabBarFrame(tabs: tabs), outset: 10, top: surface.minY),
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
