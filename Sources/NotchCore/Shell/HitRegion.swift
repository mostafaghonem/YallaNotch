import CoreGraphics

/// The part of the screen that reacts to the pointer.
public struct HitRegion: Equatable, Sendable {
    public let rects: [CGRect]

    /// Edges are inclusive, unlike `CGRect.contains`: the pointer rests exactly on the screen's `maxY`.
    public func contains(_ p: CGPoint) -> Bool {
        rects.contains { rect in
            p.x >= rect.minX && p.x <= rect.maxX && p.y >= rect.minY && p.y <= rect.maxY
        }
    }
}
