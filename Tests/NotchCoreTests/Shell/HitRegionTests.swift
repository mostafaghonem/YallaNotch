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

    // Expanded surface: x 305...1165, y 740...956. Tab bar: x 485...985, y 698...732.
    @Test func expandedSurfaceIsOutsetTenOnSidesAndBottom() {
        #expect(contains(.expanded, 295, 900))
        #expect(!contains(.expanded, 294, 900))
        #expect(contains(.expanded, 1175, 900))
        #expect(!contains(.expanded, 1176, 900))
        #expect(contains(.expanded, 310, 730))
        #expect(!contains(.expanded, 310, 729))
    }

    @Test func expandedTabBarIsOutsetTenAndJoinedAcrossTheGap() {
        for y in stride(from: CGFloat(732), through: 740, by: 1) {
            #expect(contains(.expanded, 735, y))
        }
        #expect(contains(.expanded, 475, 712))
        #expect(!contains(.expanded, 474, 712))
        #expect(contains(.expanded, 995, 712))
        #expect(!contains(.expanded, 996, 712))
        #expect(contains(.expanded, 735, 688))
        #expect(!contains(.expanded, 735, 687))
    }

    @Test func secondDisplayTopRowCountsAsInside() {
        let region = SurfaceLayout(geometry: plainGeometry(externalFrame)).hitRegion(for: .idle)
        #expect(region.contains(CGPoint(x: 2430, y: 956)))
        #expect(region.contains(CGPoint(x: 2430, y: 957)))
        #expect(!region.contains(CGPoint(x: 2349, y: 956)))
        #expect(!region.contains(CGPoint(x: 735, y: 956)))
    }
}
