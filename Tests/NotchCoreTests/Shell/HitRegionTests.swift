import CoreGraphics
import Testing
@testable import NotchCore

struct HitRegionTests {
    let layout = SurfaceLayout(geometry: builtInGeometry)

    private func contains(_ state: SurfaceState, _ x: CGFloat, _ y: CGFloat) -> Bool {
        layout.hitRegion(for: state).contains(CGPoint(x: x, y: y))
    }

    @Test(arguments: [SurfaceState.idle, .pill, .alert])
    func closedRegionsMatchTheSurface(state: SurfaceState) {
        let frame = layout.surfaceFrame(for: state)
        #expect(contains(state, frame.minX, frame.minY))
        #expect(contains(state, frame.maxX, frame.minY))
        #expect(!contains(state, frame.minX - 1, 940))
        #expect(!contains(state, frame.maxX + 1, 940))
        #expect(!contains(state, 735, frame.minY - 1))
    }

    @Test(arguments: [SurfaceState.idle, .pill, .alert, .expanded])
    func topPixelRowCountsAsInside(state: SurfaceState) {
        #expect(contains(state, 735, 956))
        #expect(contains(state, 735, 957))
        #expect(!contains(state, 735, 957.001))
        #expect(!contains(state, 735, 958))
    }

    // Expanded surface: x 395...1075, y 768...956. Tab bar: x 575...895, y 726...760.
    @Test func expandedSurfaceIsOutsetTenOnSidesAndBottom() {
        #expect(contains(.expanded, 385, 900))
        #expect(!contains(.expanded, 384, 900))
        #expect(contains(.expanded, 1085, 900))
        #expect(!contains(.expanded, 1086, 900))
        #expect(contains(.expanded, 400, 758))
        #expect(!contains(.expanded, 400, 757))
    }

    @Test func expandedTabBarIsOutsetTenAndJoinedAcrossTheGap() {
        for y in stride(from: CGFloat(760), through: 768, by: 1) {
            #expect(contains(.expanded, 735, y))
        }
        #expect(contains(.expanded, 565, 740))
        #expect(!contains(.expanded, 564, 740))
        #expect(contains(.expanded, 905, 740))
        #expect(!contains(.expanded, 906, 740))
        #expect(contains(.expanded, 735, 716))
        #expect(!contains(.expanded, 735, 715))
    }

    @Test func secondDisplayTopRowCountsAsInside() {
        let region = SurfaceLayout(geometry: plainGeometry(externalFrame)).hitRegion(for: .idle)
        #expect(region.contains(CGPoint(x: 2430, y: 956)))
        #expect(region.contains(CGPoint(x: 2430, y: 957)))
        #expect(!region.contains(CGPoint(x: 2349, y: 956)))
        #expect(!region.contains(CGPoint(x: 735, y: 956)))
    }
}
