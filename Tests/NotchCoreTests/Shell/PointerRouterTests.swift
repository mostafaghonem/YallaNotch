import CoreGraphics
import Foundation
import Testing
@testable import NotchCore

struct PointerRouterTests {
    let layout = SurfaceLayout(geometry: builtInGeometry)
    var idle: HitRegion { layout.hitRegion(for: .idle) }
    var expanded: HitRegion { layout.hitRegion(for: .expanded) }

    let onNotch = CGPoint(x: 735, y: 940)
    /// Inside the expanded region only.
    let belowNotch = CGPoint(x: 735, y: 800)
    let outside = CGPoint(x: 100, y: 500)

    private func sample(
        _ location: CGPoint, down: Bool = false, files: Bool = false, click: Bool = false
    ) -> PointerRouter.Sample {
        .init(location: location, isButtonDown: down, isFileDrag: files, isClick: click)
    }

    private func drag(_ location: CGPoint) -> PointerRouter.Sample {
        sample(location, down: true, files: true)
    }

    @Test func startsOutsideAndIgnoringTheMouse() {
        var router = PointerRouter()
        #expect(router.route(sample(outside), region: idle) == .init(events: [], ignoresMouse: true))
    }

    @Test func enteringAndLeavingSendOneEventEach() {
        var router = PointerRouter()
        #expect(router.route(sample(onNotch), region: idle) == .init(events: [.pointerEntered], ignoresMouse: false))
        #expect(router.route(sample(onNotch), region: idle) == .init(events: [], ignoresMouse: false))
        #expect(router.route(sample(outside), region: idle) == .init(events: [.pointerExited], ignoresMouse: true))
        #expect(router.route(sample(outside), region: idle) == .init(events: [], ignoresMouse: true))
    }

    @Test func stillPointerLeavesWhenTheRegionShrinks() {
        var router = PointerRouter()
        _ = router.route(sample(belowNotch), region: expanded)
        #expect(router.route(sample(belowNotch), region: idle) == .init(events: [.pointerExited], ignoresMouse: true))
    }

    /// A tile closes the panel from under the pointer: the region shrinks, the pointer is heard to
    /// leave, and resting there or moving below the notch opens nothing again.
    @Test func closingFromUnderThePointerDoesNotOpenAgain() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var router = PointerRouter()
        var machine = PresentationMachine()
        machine.handle(.setPinned(true), now: start)
        for event in router.route(sample(onNotch), region: idle).events { machine.handle(event, now: start) }
        machine.handle(.clicked, now: start)
        _ = router.route(sample(belowNotch, click: true), region: expanded)
        machine.handle(.escape, now: start)
        machine.handle(.pointerExited, now: start)
        #expect(!machine.isExpanded)
        let after = router.route(sample(belowNotch), region: idle)
        #expect(after.events == [.pointerExited])
        for event in after.events { machine.handle(event, now: start) }
        #expect(router.route(sample(CGPoint(x: 736, y: 800)), region: idle).events.isEmpty)
        #expect(machine.deadline == nil && !machine.isExpanded)
    }

    @Test func expandingUnderThePointerSendsNothing() {
        var router = PointerRouter()
        _ = router.route(sample(onNotch), region: idle)
        #expect(router.route(sample(onNotch), region: expanded) == .init(events: [], ignoresMouse: false))
    }

    var alert: HitRegion { layout.hitRegion(for: .alert) }
    /// Inside the alert region only, beside the notch.
    let besideNotch = CGPoint(x: 560, y: 940)

    /// A router whose still pointer has just been grown over by an alert.
    private func grownOver() -> PointerRouter {
        var router = PointerRouter()
        _ = router.route(sample(besideNotch), region: idle)
        _ = router.route(sample(besideNotch), region: alert)
        return router
    }

    @Test(arguments: [SurfaceState.pill, .alert, .expanded])
    func regionGrowingOverAStillPointerDoesNotEnter(state: SurfaceState) {
        var router = PointerRouter()
        let point = CGPoint(x: 620, y: 940)
        _ = router.route(sample(point), region: idle)
        let region = layout.hitRegion(for: state)
        #expect(region.contains(point))
        #expect(router.route(sample(point), region: region) == .init(events: [], ignoresMouse: true))
        #expect(router.route(sample(point), region: region) == .init(events: [], ignoresMouse: true))
    }

    @Test func movingInsideAfterTheRegionGrewEnters() {
        var router = grownOver()
        let moved = CGPoint(x: 561, y: 940)
        #expect(router.route(sample(moved), region: alert) == .init(events: [.pointerEntered], ignoresMouse: false))
    }

    @Test func movingOutsideAfterTheRegionGrewSendsNothing() {
        var router = grownOver()
        #expect(router.route(sample(outside), region: alert) == .init(events: [], ignoresMouse: true))
    }

    @Test func clickAfterTheRegionGrewEntersAndClicks() {
        var router = grownOver()
        let output = router.route(sample(besideNotch, down: true, click: true), region: alert)
        #expect(output == .init(events: [.pointerEntered, .clicked], ignoresMouse: false))
    }

    @Test func fileDragAfterTheRegionGrewEnters() {
        var router = grownOver()
        let output = router.route(drag(besideNotch), region: alert)
        #expect(output == .init(events: [.pointerEntered, .fileDragEntered], ignoresMouse: false))
    }

    @Test func regionShrinkingAndGrowingUnderAStillPointerDoesNotReenter() {
        var router = PointerRouter()
        _ = router.route(sample(besideNotch), region: alert)
        #expect(router.route(sample(besideNotch), region: idle).events == [.pointerExited])
        #expect(router.route(sample(besideNotch), region: alert) == .init(events: [], ignoresMouse: true))
    }

    @Test func routerWithNoEarlierSampleEntersAStillPointer() {
        var router = PointerRouter()
        #expect(router.route(sample(besideNotch), region: alert) == .init(events: [.pointerEntered], ignoresMouse: false))
    }

    @Test func clickInsideIsForwarded() {
        var router = PointerRouter()
        _ = router.route(sample(onNotch), region: idle)
        #expect(router.route(sample(onNotch, down: true, click: true), region: idle).events == [.clicked])
    }

    @Test func clickAsTheFirstSampleInsideEntersThenClicks() {
        var router = PointerRouter()
        #expect(router.route(sample(onNotch, down: true, click: true), region: idle).events == [.pointerEntered, .clicked])
    }

    @Test func clickOutsideIsNotForwarded() {
        var router = PointerRouter()
        #expect(router.route(sample(outside, down: true, click: true), region: idle) == .init(events: [], ignoresMouse: true))
    }

    @Test func fileDragEnteringIsReportedOnce() {
        var router = PointerRouter()
        #expect(router.route(drag(outside), region: idle) == .init(events: [], ignoresMouse: true))
        #expect(router.route(drag(onNotch), region: idle) == .init(events: [.pointerEntered, .fileDragEntered], ignoresMouse: false))
        #expect(router.route(drag(onNotch), region: expanded) == .init(events: [], ignoresMouse: false))
    }

    /// The drag pasteboard can be filled after the pointer is already inside.
    @Test func dragRecognisedWhileAlreadyInsideStillEnters() {
        var router = PointerRouter()
        _ = router.route(sample(onNotch, down: true), region: idle)
        #expect(router.route(drag(onNotch), region: idle).events == [.fileDragEntered])
    }

    @Test func fileDragLeavingIsReported() {
        var router = PointerRouter()
        _ = router.route(drag(onNotch), region: idle)
        let output = router.route(drag(outside), region: expanded)
        #expect(output == .init(events: [.pointerExited, .fileDragExited], ignoresMouse: true))
    }

    @Test func dropSendsNoFileDragExit() {
        var router = PointerRouter()
        _ = router.route(drag(onNotch), region: idle)
        #expect(router.route(sample(onNotch), region: expanded) == .init(events: [], ignoresMouse: false))
        #expect(router.route(sample(outside), region: expanded).events == [.pointerExited])
    }

    @Test func releaseFirstSeenOutsideSendsNoFileDragExit() {
        var router = PointerRouter()
        _ = router.route(drag(onNotch), region: idle)
        #expect(router.route(sample(outside), region: expanded).events == [.pointerExited])
    }

    @Test func dropKeepsTheSurfaceOpen() {
        var router = PointerRouter()
        var machine = PresentationMachine()
        let now = Date(timeIntervalSinceReferenceDate: 1000)
        for event in router.route(drag(onNotch), region: idle).events { machine.handle(event, now: now) }
        for event in router.route(sample(onNotch), region: expanded).events { machine.handle(event, now: now) }
        #expect(machine.isExpanded)
        #expect(machine.deadline == nil)
    }

    @Test func jumpingAcrossTheRegionBetweenSamplesSendsNothing() {
        var router = PointerRouter()
        _ = router.route(sample(CGPoint(x: 100, y: 940)), region: idle)
        #expect(router.route(sample(CGPoint(x: 1400, y: 940)), region: idle) == .init(events: [], ignoresMouse: true))
    }

    @Test func jumpingOutFromInsideLeavesAtOnce() {
        var router = PointerRouter()
        _ = router.route(sample(onNotch), region: idle)
        #expect(router.route(sample(CGPoint(x: 3000, y: -50)), region: idle) == .init(events: [.pointerExited], ignoresMouse: true))
    }

    @Test func pointerOnAnotherDisplayIsOutside() {
        var router = PointerRouter()
        let secondDisplay = CGPoint(x: 2200, y: 940)
        #expect(router.route(sample(secondDisplay), region: expanded) == .init(events: [], ignoresMouse: true))
    }

    @Test func topmostPixelRowIsInside() {
        var router = PointerRouter()
        let top = CGPoint(x: 735, y: 956)
        #expect(router.route(sample(top), region: idle) == .init(events: [.pointerEntered], ignoresMouse: false))
    }
}

struct FileDragDetectorTests {
    @Test func unchangedPasteboardIsNotADrag() {
        var detector = FileDragDetector(changeCount: 4)
        #expect(!detector.isFileDrag(changeCount: 4, isButtonDown: true) { true })
    }

    @Test func newFileContentWithTheButtonDownIsADrag() {
        var detector = FileDragDetector(changeCount: 4)
        #expect(detector.isFileDrag(changeCount: 5, isButtonDown: true) { true })
        #expect(!detector.isFileDrag(changeCount: 5, isButtonDown: false) { true })
    }

    /// A text selection after a file drag must not look like another file drag.
    @Test func mouseDownForgetsTheEarlierDrag() {
        var detector = FileDragDetector(changeCount: 4)
        _ = detector.isFileDrag(changeCount: 5, isButtonDown: true) { true }
        detector.mouseDown(changeCount: 5)
        #expect(!detector.isFileDrag(changeCount: 5, isButtonDown: true) { true })
    }

    @Test func typesAreReadOncePerChange() {
        var detector = FileDragDetector(changeCount: 4)
        var reads = 0
        for _ in 0..<3 {
            #expect(!detector.isFileDrag(changeCount: 5, isButtonDown: true) { reads += 1; return false })
        }
        #expect(reads == 1)
    }
}
