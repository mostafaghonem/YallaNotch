import CoreGraphics
import Testing
@testable import NotchCore

struct SurfaceLayoutTests {
    let layout = SurfaceLayout(geometry: builtInGeometry)

    @Test(arguments: [
        (SurfaceState.idle, CGSize(width: 179, height: 32)),
        (.pill, CGSize(width: 267, height: 32)),
        (.alert, CGSize(width: 419, height: 32)),
        (.expanded, CGSize(width: 860, height: 216)),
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
        // Expanded bottom is 956 - 216 = 740; tab bar top is 732, height 34.
        #expect(layout.tabBarFrame == CGRect(x: 485, y: 698, width: 500, height: 34))
    }

    @Test(arguments: [(1, 60.0), (2, 112), (6, 320), (9, 476), (10, 500), (12, 500)])
    func tabBarShrinksToItsTabsAndStaysCentred(tabs: Int, width: Double) {
        #expect(layout.tabBarFrame(tabs: tabs) == CGRect(x: 735 - width / 2, y: 698, width: width, height: 34))
    }

    @Test func theHitRegionFollowsAShorterTabBar() {
        // Inside the full bar, outside the bar of two tabs and its 10 points.
        let point = CGPoint(x: 600, y: 712)
        #expect(layout.hitRegion(for: .expanded).contains(point))
        #expect(!layout.hitRegion(for: .expanded, tabs: 2).contains(point))
        #expect(layout.hitRegion(for: .expanded, tabs: 2).contains(CGPoint(x: 735, y: 712)))
    }

    @Test func tabsShareTheBarAndMirrorInArabic() {
        let bar = layout.tabBarFrame(tabs: 2)
        #expect(layout.tabFrame(0, of: 2, isRightToLeft: false).minX == bar.minX + 5)
        #expect(layout.tabFrame(1, of: 2, isRightToLeft: false).maxX == bar.maxX - 5)
        #expect(layout.tabFrame(0, of: 2, isRightToLeft: true).maxX == bar.maxX - 5)
        let last = layout.tabFrame(8, of: 9, isRightToLeft: false)
        #expect(abs(last.maxX - (layout.tabBarFrame(tabs: 9).maxX - 5)) < 0.001)
    }

    @Test func twelveTabsFitTheBarAndNoneIsUnder36Wide() {
        let bar = layout.tabBarFrame(tabs: 12)
        for index in 0..<12 {
            let frame = layout.tabFrame(index, of: 12, isRightToLeft: false)
            #expect(frame.width >= 36)
            #expect(frame.minX >= bar.minX + 5 && frame.maxX <= bar.maxX - 5 + 0.001)
        }
    }

    @Test func theContentIsAsWideAsTheSurfaceLessItsFlaredSides() {
        #expect(SurfaceLayout.contentSize.width + 32 == layout.surfaceSize(for: .expanded).width)
    }

    @Test func theContentFitsUnderTheNotch() {
        for layout in [layout, SurfaceLayout(geometry: plainGeometry(externalFrame))] {
            let below = layout.surfaceSize(for: .expanded).height - layout.surfaceSize(for: .idle).height
            // The content starts a few points under the header row.
            #expect(SurfaceLayout.contentSize.height + 4 <= below)
        }
    }

    @Test(arguments: [0, 5, 11], [false, true])
    func aTabsNameIsCentredUnderItInsideTheWindowAndOutOfTheHitRegion(index: Int, isRightToLeft: Bool) {
        for layout in [layout, SurfaceLayout(geometry: plainGeometry(externalFrame))] {
            let label = layout.tabLabelFrame(
                size: CGSize(width: 150, height: 22), index: index, of: 12, isRightToLeft: isRightToLeft)
            #expect(label.midX == layout.tabFrame(index, of: 12, isRightToLeft: isRightToLeft).midX)
            #expect(layout.panelFrame.contains(label))
            // Touching would count: the edges of a hit region are inclusive.
            for rect in layout.hitRegion(for: .expanded, tabs: 12).rects {
                #expect(label.maxY < rect.minY || !rect.intersects(label))
            }
            #expect(label.maxY < layout.tabBarFrame(tabs: 12).minY - 10)
        }
    }

    @Test func aWideNameIsKeptInsideTheWindow() {
        let tiny = SurfaceLayout(geometry: plainGeometry(CGRect(x: 0, y: 0, width: 150, height: 400)))
        let label = tiny.tabLabelFrame(
            size: CGSize(width: 200, height: 22), index: 0, of: 9, isRightToLeft: false)
        #expect(label.minX >= tiny.panelFrame.minX)
        #expect(label.maxX <= tiny.panelFrame.maxX)
    }

    @Test func panelFrameIs940WideAnd90TallerThanExpanded() {
        #expect(layout.panelFrame == CGRect(x: 265, y: 650, width: 940, height: 306))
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
        #expect(external.surfaceSize(for: .expanded) == CGSize(width: 860, height: 209))
        #expect(external.surfaceFrame(for: .idle) == CGRect(x: 2350, y: 931, width: 160, height: 25))
        #expect(external.panelFrame == CGRect(x: 1960, y: 657, width: 940, height: 299))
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

    // MARK: - The wings of an alert

    @Test(arguments: [
        (0.0, 0.0, 120.0), (94, 60, 120), (120, 80, 120), (150.2, 40, 151), (40, 171, 171), (400, 60, 190),
    ])
    func aWingIsAsWideAsItsLongerSide(leading: CGFloat, trailing: CGFloat, wing: CGFloat) {
        #expect(layout.alertWing(for: AlertNeeds(leading: leading, trailing: trailing)) == wing)
    }

    @Test(arguments: [
        // Both sides less the middle, halved: the strip is as wide as the two together.
        (100.0, 80.0, 120.0), (300, 130, 135), (300.5, 130, 136), (500, 200, 190),
    ])
    func withoutACameraTheStripIsAsWideAsBothSides(leading: CGFloat, trailing: CGFloat, wing: CGFloat) {
        let external = SurfaceLayout(geometry: plainGeometry(externalFrame))
        #expect(external.alertWing(for: AlertNeeds(leading: leading, trailing: trailing)) == wing)
    }

    @Test(arguments: [120.0, 151, 190])
    func anAlertsSizeFrameAndHitRegionFollowItsWing(wing: CGFloat) {
        let size = layout.surfaceSize(for: .alert, alertWing: wing)
        #expect(size == CGSize(width: 179 + 2 * wing, height: 32))
        let frame = layout.surfaceFrame(for: .alert, alertWing: wing)
        #expect(frame.size == size)
        #expect(frame.midX == layout.surfaceFrame(for: .idle).midX)
        let region = layout.hitRegion(for: .alert, alertWing: wing)
        #expect(region.rects.count == 1)
        #expect(region.rects[0].minX == frame.minX && region.rects[0].maxX == frame.maxX)
        #expect(region.rects[0].minY == frame.minY)
    }

    @Test func theWingChangesNoOtherState() {
        for state in [SurfaceState.idle, .pill, .expanded] {
            #expect(layout.surfaceSize(for: state, alertWing: 190) == layout.surfaceSize(for: state))
        }
    }

    @Test func aNarrowScreenCapsTheStripAndTheRoomInIt() {
        let narrow = SurfaceLayout(geometry: plainGeometry(CGRect(x: 0, y: 0, width: 432, height: 600)))
        #expect(narrow.surfaceSize(for: .alert, alertWing: 190).width == 400)
        #expect(narrow.surfaceFrame(for: .alert, alertWing: 190).minX == 16)
        #expect(narrow.alertFitsOneLine(AlertNeeds(leading: 300, trailing: 100)))
        #expect(!narrow.alertFitsOneLine(AlertNeeds(leading: 300, trailing: 101)))
    }

    @Test func aMessageFitsOneLineUpToTheWidestWing() {
        #expect(layout.alertFitsOneLine(AlertNeeds(leading: 190, trailing: 60)))
        #expect(!layout.alertFitsOneLine(AlertNeeds(leading: 190.5, trailing: 60)))
        let external = SurfaceLayout(geometry: plainGeometry(externalFrame))
        #expect(external.alertFitsOneLine(AlertNeeds(leading: 440, trailing: 100)))
        #expect(!external.alertFitsOneLine(AlertNeeds(leading: 441, trailing: 100)))
    }
}
