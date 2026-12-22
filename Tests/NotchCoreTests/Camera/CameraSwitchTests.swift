import Testing

@testable import NotchCore

private let builtIn = CameraDevice(id: "built-in", name: "Built-in", isBuiltIn: true, isContinuity: false)
private let external = CameraDevice(id: "usb", name: "USB", isBuiltIn: false, isContinuity: false)
private let phone = CameraDevice(id: "phone", name: "Phone", isBuiltIn: false, isContinuity: true)

private func suspended(_ device: CameraDevice) -> CameraDevice {
    CameraDevice(
        id: device.id, name: device.name, isBuiltIn: device.isBuiltIn, isContinuity: device.isContinuity,
        isSuspended: true)
}

/// A switch whose tab is on screen with access given and these cameras, and the start it asked for.
private func shown(
    _ devices: [CameraDevice] = [builtIn], picked: String? = nil
) -> (CameraSwitch, CameraCommand?) {
    var camera = CameraSwitch(pickedID: picked)
    _ = camera.handle(.shown(.authorized))
    let command = camera.handle(.devices(devices))
    return (camera, command)
}

private func running(_ devices: [CameraDevice] = [builtIn], picked: String? = nil) -> CameraSwitch {
    var (camera, _) = shown(devices, picked: picked)
    _ = camera.handle(.started(ticket: camera.ticket))
    return camera
}

struct CameraSwitchTests {
    @Test func nothingRunsBeforeTheTabIsShown() {
        var camera = CameraSwitch()
        #expect(camera.handle(.permission(.authorized)) == nil)
        #expect(camera.handle(.devices([builtIn])) == nil)
        #expect(camera.state == .off)
    }

    @Test func showingTheTabStartsTheCamera() {
        var (camera, command) = shown()
        #expect(command == .start(deviceID: "built-in", ticket: 1))
        #expect(camera.state == .starting)
        #expect(camera.handle(.started(ticket: 1)) == nil)
        #expect(camera.state == .running)
    }

    @Test func itWaitsForTheListOfCamerasBeforeSayingThereIsNone() {
        var camera = CameraSwitch()
        #expect(camera.handle(.shown(.authorized)) == nil)
        #expect(camera.state == .looking)
        #expect(camera.handle(.devices([])) == nil)
        #expect(camera.state == .noCamera)
    }

    @Test(arguments: [
        (CameraPermission.notDetermined, CameraState.needsAccess), (.denied, .denied), (.restricted, .restricted),
    ])
    func withoutAccessNothingRuns(permission: CameraPermission, state: CameraState) {
        var camera = CameraSwitch()
        #expect(camera.handle(.shown(permission)) == nil)
        #expect(camera.handle(.devices([builtIn])) == nil)
        #expect(camera.state == state)
    }

    @Test func allowingAccessOnTheTabStarts() {
        var camera = CameraSwitch()
        _ = camera.handle(.shown(.notDetermined))
        _ = camera.handle(.devices([builtIn]))
        #expect(camera.handle(.permission(.authorized)) == .start(deviceID: "built-in", ticket: 1))
    }

    @Test func allowingAccessAfterTheTabWasLeftStartsNothing() {
        var camera = CameraSwitch()
        _ = camera.handle(.shown(.notDetermined))
        _ = camera.handle(.hidden)
        #expect(camera.handle(.permission(.authorized)) == nil)
        #expect(camera.state == .off)
    }

    @Test func accessTakenAwayIsNoticedWhenTheTabIsNextShown() {
        var camera = running()
        #expect(camera.handle(.hidden) == .stop)
        #expect(camera.handle(.shown(.denied)) == nil)
        #expect(camera.state == .denied)
    }

    @Test(arguments: [false, true])
    func leavingTheTabStops(wasRunning: Bool) {
        var camera = wasRunning ? running() : shown().0
        #expect(camera.handle(.hidden) == .stop)
        #expect(camera.state == .off)
        #expect(camera.handle(.hidden) == nil)
    }

    @Test(arguments: [
        (CameraSwitch.Event.slept, CameraSwitch.Event.woke),
        (.displaySlept, .displayWoke),
        (.sessionResigned, .sessionBecameActive),
        (.screenLocked, .screenUnlocked),
    ])
    func sleepAndAnotherUserStopAndComingBackResumes(away: CameraSwitch.Event, back: CameraSwitch.Event) {
        var camera = running()
        #expect(camera.handle(away) == .stop)
        #expect(camera.state == .off)
        #expect(camera.handle(back) == .start(deviceID: "built-in", ticket: 2))
    }

    @Test func aLostUnlockIsMadeGoodWhenTheTabIsNextShown() {
        var camera = running()
        #expect(camera.handle(.screenLocked) == .stop)
        _ = camera.handle(.hidden)
        #expect(camera.handle(.shown(.authorized)) == nil)
        #expect(camera.handle(.devices([builtIn])) == .start(deviceID: "built-in", ticket: 2))
    }

    /// A dark wake ends the system's sleep while the displays stay dark.
    @Test func everyReasonToStayOffHasToEnd() {
        var camera = running()
        _ = camera.handle(.displaySlept)
        _ = camera.handle(.slept)
        #expect(camera.handle(.woke) == nil)
        #expect(camera.handle(.displayWoke) == .start(deviceID: "built-in", ticket: 2))
    }

    @Test func comingBackAfterTheTabWasLeftStartsNothing() {
        var camera = running()
        _ = camera.handle(.slept)
        _ = camera.handle(.hidden)
        #expect(camera.handle(.woke) == nil)
    }

    @Test func openCloseOpenIgnoresEverythingFromTheFirstStart() {
        var (camera, first) = shown()
        #expect(first == .start(deviceID: "built-in", ticket: 1))
        #expect(camera.handle(.hidden) == .stop)
        #expect(camera.handle(.shown(.authorized)) == nil)
        #expect(camera.handle(.devices([builtIn])) == .start(deviceID: "built-in", ticket: 2))
        #expect(camera.handle(.started(ticket: 1)) == nil)
        #expect(camera.state == .starting)
        #expect(camera.handle(.failed(ticket: 1)) == nil)
        #expect(camera.handle(.interrupted(ticket: 1)) == nil)
        #expect(camera.state == .starting)
        _ = camera.handle(.started(ticket: 2))
        #expect(camera.state == .running)
    }

    @Test func aLateStartNeverUndoesAStop() {
        var (camera, _) = shown()
        #expect(camera.handle(.hidden) == .stop)
        #expect(camera.handle(.started(ticket: 1)) == nil)
        #expect(camera.state == .off)
    }

    @Test(arguments: [true, false])
    func aLostSessionReleasesTheCameraAndIsNotRetriedByItself(interrupted: Bool) {
        var camera = running()
        let event: CameraSwitch.Event = interrupted ? .interrupted(ticket: 1) : .failed(ticket: 1)
        #expect(camera.handle(event) == .stop)
        #expect(camera.state == .lost(interrupted ? .interrupted : .failed))
        #expect(camera.handle(.devices([builtIn])) == nil)
        #expect(camera.handle(.woke) == nil)
        #expect(camera.handle(.retry) == .start(deviceID: "built-in", ticket: 2))
    }

    @Test func showingTheTabAgainTriesALostCameraAgain() {
        var camera = running()
        _ = camera.handle(.failed(ticket: 1))
        _ = camera.handle(.hidden)
        _ = camera.handle(.shown(.authorized))
        #expect(camera.handle(.devices([builtIn])) == .start(deviceID: "built-in", ticket: 2))
    }

    @Test func unpluggingTheCameraInUseSaysSoAndKeepsThePick() {
        var camera = running([builtIn, external], picked: "usb")
        #expect(camera.handle(.devices([builtIn])) == .stop)
        #expect(camera.state == .lost(.disconnected))
        #expect(camera.pickedID == "usb")
        #expect(camera.handle(.retry) == .start(deviceID: "built-in", ticket: 2))
    }

    @Test func pluggingItBackResumes() {
        var camera = running([builtIn, external], picked: "usb")
        _ = camera.handle(.devices([builtIn]))
        #expect(camera.handle(.devices([builtIn, external])) == .start(deviceID: "usb", ticket: 2))
    }

    @Test func unpluggingTheOnlyCameraIsALossNotAMissingCamera() {
        var camera = running()
        _ = camera.handle(.devices([]))
        #expect(camera.state == .lost(.disconnected))
    }

    @Test func theOnlyCameraComingBackResumes() {
        var camera = running()
        _ = camera.handle(.devices([]))
        #expect(camera.handle(.devices([builtIn])) == .start(deviceID: "built-in", ticket: 2))
    }

    @Test func anUnplugReportedFirstByTheSessionIsStillSaidToBeOne() {
        var camera = running([builtIn, external], picked: "usb")
        _ = camera.handle(.failed(ticket: 1))
        #expect(camera.handle(.devices([builtIn])) == nil)
        #expect(camera.state == .lost(.disconnected))
    }

    @Test func unpluggingAnotherCameraChangesNothing() {
        var camera = running([builtIn, external])
        #expect(camera.handle(.devices([builtIn])) == nil)
        #expect(camera.state == .running)
    }

    @Test func aClosedLidStopsAndOpeningItResumes() {
        var camera = running()
        #expect(camera.handle(.devices([suspended(builtIn)])) == .stop)
        #expect(camera.state == .suspended)
        #expect(camera.handle(.devices([builtIn])) == .start(deviceID: "built-in", ticket: 2))
    }

    /// The session may report the closed lid before the device says that it is suspended.
    @Test(arguments: [CameraSwitch.Event.interrupted(ticket: 1), .failed(ticket: 1)])
    func aTroubleThatTurnsOutToBeAClosedLidSaysSoAndResumes(event: CameraSwitch.Event) {
        var camera = running()
        _ = camera.handle(event)
        _ = camera.handle(.devices([suspended(builtIn)]))
        #expect(camera.state == .suspended)
        #expect(camera.handle(.devices([builtIn])) == .start(deviceID: "built-in", ticket: 2))
    }

    /// Likewise the session may report an interruption before the Mac says that it is going away.
    @Test(arguments: [
        (CameraSwitch.Event.slept, CameraSwitch.Event.woke),
        (.displaySlept, .displayWoke),
        (.sessionResigned, .sessionBecameActive),
        (.screenLocked, .screenUnlocked),
    ])
    func aTroubleJustBeforeGoingAwayDoesNotOutlastIt(away: CameraSwitch.Event, back: CameraSwitch.Event) {
        var camera = running()
        _ = camera.handle(.interrupted(ticket: 1))
        _ = camera.handle(away)
        #expect(camera.handle(back) == .start(deviceID: "built-in", ticket: 2))
    }

    @Test func pickingAnotherCameraSwitchesAndForgetsTheTrouble() {
        var camera = running([builtIn, external])
        #expect(camera.handle(.picked("usb")) == .start(deviceID: "usb", ticket: 2))
        #expect(camera.state == .starting)
        _ = camera.handle(.failed(ticket: 2))
        #expect(camera.handle(.picked("built-in")) == .start(deviceID: "built-in", ticket: 3))
    }

    @Test func thePickerIsThereForMoreThanOneCamera() {
        #expect(!running().showsPicker)
        #expect(running([builtIn, external]).showsPicker)
    }

    @Test func withoutABuiltInCameraOneIsOfferedAndNotTaken() {
        var (camera, command) = shown([phone])
        #expect(command == nil)
        #expect(camera.state == .chooseCamera)
        #expect(camera.showsPicker)
        #expect(camera.handle(.picked("phone")) == .start(deviceID: "phone", ticket: 1))
    }
}

struct CameraChoiceTests {
    @Test func theBuiltInCameraIsTheDefaultWhereverItIsListed() {
        #expect(CameraSwitch.device(in: [phone, external, builtIn], picked: nil) == builtIn)
    }

    @Test func thePickWinsWhileItIsThere() {
        #expect(CameraSwitch.device(in: [builtIn, phone], picked: "phone") == phone)
        #expect(CameraSwitch.device(in: [builtIn], picked: "phone") == builtIn)
    }

    @Test(arguments: [external, phone])
    func noOtherCameraIsUsedUnasked(device: CameraDevice) {
        #expect(CameraSwitch.device(in: [device], picked: nil) == nil)
    }
}
