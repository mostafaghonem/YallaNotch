import CoreGraphics
import Testing
@testable import NotchCore

/// Real numbers from the built-in display of the development Mac.
let builtInFrame = CGRect(x: 0, y: 0, width: 1470, height: 956)
let builtInLeft = CGRect(x: 0, y: 924, width: 645.5, height: 32)
let builtInRight = CGRect(x: 824.5, y: 924, width: 645.5, height: 32)
/// A second display without a notch.
let externalFrame = CGRect(x: 1470, y: -124, width: 1920, height: 1080)

let builtInGeometry = NotchGeometry(
    screenFrame: builtInFrame, safeAreaTop: 32,
    auxiliaryTopLeft: builtInLeft, auxiliaryTopRight: builtInRight, menuBarHeight: 33)

func plainGeometry(_ frame: CGRect, menuBarHeight: CGFloat = 25) -> NotchGeometry {
    NotchGeometry(
        screenFrame: frame, safeAreaTop: 0,
        auxiliaryTopLeft: nil, auxiliaryTopRight: nil, menuBarHeight: menuBarHeight)
}

struct NotchGeometryTests {
    @Test func builtInDisplayHasA179By32Notch() {
        #expect(builtInGeometry.screenFrame == builtInFrame)
        #expect(builtInGeometry.hasHardwareNotch)
        #expect(builtInGeometry.notchSize == CGSize(width: 179, height: 32))
    }

    @Test func notchWidthUsesWidthsOnlySoAnyOriginWorks() {
        let geometry = NotchGeometry(
            screenFrame: builtInFrame.offsetBy(dx: -1470, dy: 300), safeAreaTop: 32,
            auxiliaryTopLeft: builtInLeft, auxiliaryTopRight: builtInRight, menuBarHeight: 33)
        #expect(geometry.notchSize == CGSize(width: 179, height: 32))
    }

    @Test(arguments: [
        (CGFloat(0), true, true),
        (CGFloat(32), false, true),
        (CGFloat(32), true, false),
        (CGFloat(32), false, false),
    ])
    func noNotchWithoutBothAreasAndASafeArea(safeTop: CGFloat, hasLeft: Bool, hasRight: Bool) {
        let geometry = NotchGeometry(
            screenFrame: builtInFrame, safeAreaTop: safeTop,
            auxiliaryTopLeft: hasLeft ? builtInLeft : nil,
            auxiliaryTopRight: hasRight ? builtInRight : nil, menuBarHeight: 33)
        #expect(!geometry.hasHardwareNotch)
        #expect(geometry.notchSize == CGSize(width: 160, height: 33))
    }

    @Test(arguments: [(CGFloat(0), CGFloat(24)), (23, 24), (24, 24), (25, 25)])
    func fallbackHeightIsAtLeast24(menuBar: CGFloat, height: CGFloat) {
        let geometry = plainGeometry(externalFrame, menuBarHeight: menuBar)
        #expect(geometry.notchSize == CGSize(width: 160, height: height))
    }
}
