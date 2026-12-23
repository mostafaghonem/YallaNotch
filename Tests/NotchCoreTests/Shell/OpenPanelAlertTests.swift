import CoreGraphics
import Foundation
import Testing

@testable import NotchCore

/// An alert that stands in the open panel's top row: what a click on it does, and what gives way.
struct OpenPanelAlertTests {
    private func alert(_ kind: AlertKind, tab: ModuleID? = nil, handlesClick: Bool = false) -> NotchAlert {
        NotchAlert(
            kind: kind, symbol: "bolt", message: "", trailing: nil, tint: .neutral,
            createdAt: Date(timeIntervalSinceReferenceDate: 0), tab: tab, handlesClick: handlesClick)
    }

    @Test func onlyAnAlertWithSomethingToDoTakesAClick() {
        #expect(alert(.prayerTime, tab: .prayer, handlesClick: true).takesClickInOpenPanel)
        #expect(alert(.linkCleaned, handlesClick: true).takesClickInOpenPanel)
        #expect(alert(.airDropSent, tab: .tray).takesClickInOpenPanel)
        #expect(alert(.taskStarted, tab: .tasks).takesClickInOpenPanel)
        for kind in [AlertKind.charging, .lowBattery, .timerFinished] {
            #expect(!alert(kind).takesClickInOpenPanel)
        }
    }

    @Test func anAlertThatAModuleDealsWithSelectsNoTab() {
        let prayer = alert(.prayerTime, tab: .prayer, handlesClick: true)
        #expect(OpenAlertClick(prayer, moduleDealtWithIt: true) == .dealtWith)
        #expect(OpenAlertClick(alert(.linkCleaned, handlesClick: true), moduleDealtWithIt: true) == .dealtWith)
    }

    @Test func anAlertNoModuleDealsWithSelectsItsTab() {
        #expect(OpenAlertClick(alert(.airDropSent, tab: .tray), moduleDealtWithIt: false) == .selectTab(.tray))
        let unhandled = alert(.prayerTime, tab: .prayer, handlesClick: true)
        #expect(OpenAlertClick(unhandled, moduleDealtWithIt: false) == .selectTab(.prayer))
    }

    @Test func aClickOnAnAlertWithNothingToDoLeavesIt() {
        #expect(OpenAlertClick(alert(.charging), moduleDealtWithIt: false) == .ignored)
    }

    @Test func thePressThatOpensThePanelDoesNotPressItsAlert() {
        var gate = AlertPressGate()
        gate.pressBegan(surfaceWasExpanded: false)
        #expect(!gate.lets)
        gate.pressBegan(surfaceWasExpanded: true)
        #expect(gate.lets)
    }

    // MARK: - The top row

    private func layout(notch: CGFloat?, screen: CGFloat = 1470) -> SurfaceLayout {
        let side = notch.map { (screen - $0) / 2 }
        return SurfaceLayout(geometry: NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: screen, height: 956), safeAreaTop: notch == nil ? 0 : 32,
            auxiliaryTopLeft: side.map { CGRect(x: 0, y: 924, width: $0, height: 32) },
            auxiliaryTopRight: side.map { CGRect(x: screen - $0, y: 924, width: $0, height: 32) },
            menuBarHeight: 24))
    }

    /// The row is 828 wide and its accessories start 14 in, 400 from the middle. They need 8 of
    /// air before the strip, which is the notch and two wings wide.
    @Test(arguments: [
        // The built-in display, notch 179: half the widest strip is 279.5.
        (CGFloat?(179), CGFloat(190), CGFloat(112.5)),
        (179, 120, 182.5),
        // A wider notch, as with "More Space".
        (220, 190, 92),
        // No camera: the stand-in is 160 wide.
        (nil, 190, 122),
    ])
    func accessoriesGiveWayOnlyWhereTheyWouldTouchTheStrip(notch: CGFloat?, wing: CGFloat, room: CGFloat) {
        let layout = layout(notch: notch)
        #expect(!layout.headerAccessoriesGiveWay(width: room, inset: 14, alertWing: wing))
        #expect(layout.headerAccessoriesGiveWay(width: room + 0.5, inset: 14, alertWing: wing))
    }

    /// A screen too narrow for the strip caps it, which leaves more room beside it.
    @Test func aCappedStripLeavesMoreRoom() {
        let narrow = layout(notch: 179, screen: 500)
        #expect(narrow.surfaceSize(for: .alert, alertWing: 190).width == 468)
        #expect(!narrow.headerAccessoriesGiveWay(width: 158, inset: 14, alertWing: 190))
        #expect(narrow.headerAccessoriesGiveWay(width: 158.5, inset: 14, alertWing: 190))
    }

    @Test func noAccessoriesNeverGiveWay() {
        #expect(!layout(notch: 400).headerAccessoriesGiveWay(width: 0, inset: 14, alertWing: 190))
    }

    /// The gear's button starts 34 in from the trailing end of the row.
    @Test(arguments: [CGFloat?(179), 220, 370, nil], [CGFloat(500), 860, 1470])
    func theStripNeverReachesTheGear(notch: CGFloat?, screen: CGFloat) {
        let strip = layout(notch: notch, screen: screen).surfaceSize(for: .alert, alertWing: 190)
        #expect(strip.width / 2 <= SurfaceLayout.contentSize.width / 2 - 34)
    }

    /// Where the closed strip stands is inside the open surface, so the pointer on it keeps the
    /// panel open.
    @Test func theStripLiesWithinTheOpenSurface() {
        let layout = layout(notch: 179)
        let strip = layout.surfaceFrame(for: .alert, alertWing: 190)
        #expect(layout.surfaceFrame(for: .expanded).contains(strip))
        #expect(strip.maxY == layout.surfaceFrame(for: .expanded).maxY)
    }
}
