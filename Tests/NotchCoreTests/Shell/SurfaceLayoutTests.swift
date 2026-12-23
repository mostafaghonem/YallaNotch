import CoreGraphics
import Testing
@testable import NotchCore

struct SurfaceLayoutTests {
    let layout = SurfaceLayout(geometry: builtInGeometry)

    @Test(arguments: [
        (SurfaceState.idle, CGSize(width: 179, height: 32)),
        (.pill, CGSize(width: 267, height: 32)),
        (.alert, CGSize(width: 419, height: 32)),
        (.expanded, CGSize(width: 680, height: 188)),
    ])
    func sizesOnTheBuiltInDisplay(state: SurfaceState, size: CGSize) {
        #expect(layout.surfaceSize(for: state) == size)
    }

    @Test(arguments: [SurfaceState.idle, .pill, .alert, .expanded])
    func surfacesAreTopCentred(state: SurfaceState) {
        let frame = layout.surfaceFrame(for: state)
        #expect(frame.midX == 735)
        #expect(frame.maxY == 956)
        #expect(frame.size == layout.surfaceSize(for: state))
    }

    @Test func tabBarSitsEightPointsBelowTheExpandedSurface() {
        // Expanded bottom is 956 - 188 = 768; tab bar top is 760, height 34.
        #expect(layout.tabBarFrame == CGRect(x: 575, y: 726, width: 320, height: 34))
    }

    @Test(arguments: [(1, 60.0), (2, 112), (6, 320), (9, 320)])
    func tabBarShrinksToItsTabsAndStaysCentred(tabs: Int, width: Double) {
        #expect(layout.tabBarFrame(tabs: tabs) == CGRect(x: 735 - width / 2, y: 726, width: width, height: 34))
    }

    @Test func theHitRegionFollowsAShorterTabBar() {
        // Inside the full bar, outside the bar of two tabs and its 10 points.
        let point = CGPoint(x: 600, y: 740)
        #expect(layout.hitRegion(for: .expanded).contains(point))
        #expect(!layout.hitRegion(for: .expanded, tabs: 2).contains(point))
        #expect(layout.hitRegion(for: .expanded, tabs: 2).contains(CGPoint(x: 735, y: 740)))
    }

    @Test func tabsShareTheBarAndMirrorInArabic() {
        let bar = layout.tabBarFrame(tabs: 2)
        #expect(layout.tabFrame(0, of: 2, isRightToLeft: false).minX == bar.minX + 5)
        #expect(layout.tabFrame(1, of: 2, isRightToLeft: false).maxX == bar.maxX - 5)
        #expect(layout.tabFrame(0, of: 2, isRightToLeft: true).maxX == bar.maxX - 5)
        let last = layout.tabFrame(8, of: 9, isRightToLeft: false)
        #expect(abs(last.maxX - (layout.tabBarFrame(tabs: 9).maxX - 5)) < 0.001)
    }

    @Test(arguments: [0, 4, 8], [false, true])
    func aTabsNameIsCentredUnderItInsideTheWindowAndOutOfTheHitRegion(index: Int, isRightToLeft: Bool) {
        for layout in [layout, SurfaceLayout(geometry: plainGeometry(externalFrame))] {
            let label = layout.tabLabelFrame(
                size: CGSize(width: 150, height: 22), index: index, of: 9, isRightToLeft: isRightToLeft)
            #expect(label.midX == layout.tabFrame(index, of: 9, isRightToLeft: isRightToLeft).midX)
            #expect(layout.panelFrame.contains(label))
            // Touching would count: the edges of a hit region are inclusive.
            for rect in layout.hitRegion(for: .expanded, tabs: 9).rects {
                #expect(label.maxY < rect.minY || !rect.intersects(label))
            }
            #expect(label.maxY < layout.tabBarFrame(tabs: 9).minY - 10)
        }
    }

    @Test func aWideNameIsKeptInsideTheWindow() {
        let tiny = SurfaceLayout(geometry: plainGeometry(CGRect(x: 0, y: 0, width: 150, height: 400)))
        let label = tiny.tabLabelFrame(
            size: CGSize(width: 200, height: 22), index: 0, of: 9, isRightToLeft: false)
        #expect(label.minX >= tiny.panelFrame.minX)
        #expect(label.maxX <= tiny.panelFrame.maxX)
    }

    @Test func panelFrameIs760WideAnd90TallerThanExpanded() {
        #expect(layout.panelFrame == CGRect(x: 355, y: 678, width: 760, height: 278))
    }

    @Test func saysWhetherTheMiddleIsBehindACamera() {
        #expect(layout.hasHardwareNotch)
        #expect(!SurfaceLayout(geometry: plainGeometry(externalFrame)).hasHardwareNotch)
    }

    @Test func secondDisplayWithoutNotchGetsAFloatingPill() {
        let external = SurfaceLayout(geometry: plainGeometry(externalFrame))
        #expect(external.surfaceSize(for: .idle) == CGSize(width: 160, height: 25))
        #expect(external.surfaceSize(for: .pill) == CGSize(width: 248, height: 25))
        #expect(external.surfaceSize(for: .alert) == CGSize(width: 400, height: 25))
        #expect(external.surfaceSize(for: .expanded) == CGSize(width: 680, height: 181))
        #expect(external.surfaceFrame(for: .idle) == CGRect(x: 2350, y: 931, width: 160, height: 25))
        #expect(external.panelFrame == CGRect(x: 2050, y: 685, width: 760, height: 271))
    }

    @Test func everythingIsCappedToScreenWidthMinus32() {
        let screen = CGRect(x: -300, y: 0, width: 300, height: 600)
        let narrow = SurfaceLayout(geometry: plainGeometry(screen))
        #expect(narrow.surfaceSize(for: .idle).width == 160)
        #expect(narrow.surfaceSize(for: .pill).width == 248)
        #expect(narrow.surfaceSize(for: .alert).width == 268)
        #expect(narrow.surfaceSize(for: .expanded).width == 268)
        #expect(narrow.tabBarFrame.width == 268)
        #expect(narrow.panelFrame.width == 268)
        for state in [SurfaceState.idle, .pill, .alert, .expanded] {
            let frame = narrow.surfaceFrame(for: state)
            #expect(frame.minX >= screen.minX && frame.maxX <= screen.maxX)
        }
        #expect(narrow.panelFrame.minX == -284)
        #expect(narrow.panelFrame.maxX == -16)

        let tiny = SurfaceLayout(geometry: plainGeometry(CGRect(x: 0, y: 0, width: 150, height: 400)))
        #expect(tiny.surfaceSize(for: .idle).width == 118)
    }
}
