import Foundation
import Testing

@testable import NotchCore

@MainActor
struct QuickSettingsModelTests {
    /// Time that moves only when the test says so.
    final class Clock {
        var now = Date(timeIntervalSince1970: 1_000_000)
    }

    /// What the model asked of the panel and of the system, in order.
    final class Log: QuickActions {
        var entries: [String] = []
        func run(_ action: QuickAction) { entries.append("\(action)") }
    }

    private let sound = FakeSound()
    private let desktop = FakeDesktop()
    private let sleep = FakeSleep()
    private let clock = Clock()
    private let log = Log()
    private let suite = TestDefaults()

    private func model() -> QuickSettingsModel {
        let clock = clock
        let log = log
        return QuickSettingsModel(
            sound: sound, desktop: desktop, sleep: sleep, actions: log, defaults: suite.defaults,
            now: { clock.now },
            // Short waits only let other work run. The long ones, for the end of Don't Sleep, really
            // wait: the tests move their own clock and ask.
            pause: { wait in
                if wait > .seconds(1) { try? await Task.sleep(for: wait) } else { await Task.yield() }
            },
            closePanel: { log.entries.append("close") },
            setPinned: { log.entries.append("pin \($0)") })
    }

    @Test func nothingIsReadBeforeTheTabOpens() {
        defer { suite.remove() }
        #expect(model().reading(.darkMode) == .unknown)
        #expect(sound.changed == nil && desktop.changed == nil)
    }

    @Test func readsOnOpeningAndListensOnlyWhileOpen() {
        defer { suite.remove() }
        let model = model()
        model.shown()
        #expect(model.reading(.darkMode) == .on)
        #expect(model.reading(.hideDock) == .off)
        #expect(model.reading(.muteSound) == .off)
        sound.muted["speakers"] = true
        sound.changed?()
        #expect(model.reading(.muteSound) == .on)
        model.hidden()
        #expect(sound.changed == nil && desktop.changed == nil)
    }

    @Test func aClickShowsTheStateReadBack() async {
        defer { suite.remove() }
        let model = model()
        model.shown()
        await model.toggle(.muteSound)
        #expect(model.reading(.muteSound) == .on)
        #expect(model.note(.muteSound) == nil)
        #expect(!model.isBusy(.muteSound))
    }

    @Test func aChangeThatDidNotTakeIsSaidAndTheOldStateStays() async {
        defer { suite.remove() }
        sound.ignoresWrites = true
        desktop.ignoresWrites = true
        let model = model()
        model.shown()
        await model.toggle(.muteMicrophone)
        await model.toggle(.hideDock)
        #expect(model.reading(.muteMicrophone) == .off)
        #expect(model.note(.muteMicrophone) == .didNotTake)
        #expect(model.note(.hideDock) == .didNotTake)
    }

    @Test func aRefusedWriteDidNotTake() async {
        defer { suite.remove() }
        sound.refusesWrites = true
        let model = model()
        model.shown()
        await model.toggle(.muteSound)
        #expect(model.note(.muteSound) == .didNotTake)
    }

    @Test func aMissingDeviceIgnoresTheClick() async {
        defer { suite.remove() }
        sound.devices = [:]
        let model = model()
        model.shown()
        await model.toggle(.muteMicrophone)
        #expect(sound.writes.isEmpty)
        #expect(model.note(.muteMicrophone) == nil)
    }

    @Test func aGrantedSettingIsSentWithoutHoldingThePanel() async {
        defer { suite.remove() }
        let model = model()
        model.shown()
        await model.toggle(.darkMode)
        #expect(desktop.sent == ["darkMode false"])
        #expect(model.reading(.darkMode) == .off)
        #expect(log.entries.isEmpty)
    }

    @Test func refusedPermissionSendsNothingAndSaysSo() async {
        defer { suite.remove() }
        desktop.permissionValue = .refused
        let model = model()
        model.shown()
        await model.toggle(.darkMode)
        #expect(desktop.sent.isEmpty)
        #expect(model.note(.darkMode) == .refused)
    }

    @Test func thePanelIsHeldWhileMacOSMayAsk() async {
        defer { suite.remove() }
        desktop.permissionValue = .willAsk
        desktop.result = .refused
        let model = model()
        model.shown()
        await model.toggle(.hideDock)
        #expect(log.entries == ["pin true", "pin false"])
        #expect(model.note(.hideDock) == .refused)
    }

    @Test func noAnswerInTimeIsNotARefusal() async {
        defer { suite.remove() }
        desktop.result = .noAnswer
        let model = model()
        model.shown()
        await model.toggle(.darkMode)
        #expect(model.note(.darkMode) == .noAnswer)
    }

    @Test func aRefusalIsForgottenOnceAllowedButTheRestOnReopening() async {
        defer { suite.remove() }
        desktop.permissionValue = .refused
        sound.ignoresWrites = true
        let model = model()
        model.shown()
        await model.toggle(.darkMode)
        await model.toggle(.muteSound)
        model.hidden()
        model.shown()
        #expect(model.note(.muteSound) == nil)
        #expect(model.note(.darkMode) == .refused)
        desktop.permissionValue = .granted
        await model.checkRefusals()
        #expect(model.note(.darkMode) == nil)
    }

    @Test func aNoteGoesWhenTheStateChangesByItself() async {
        defer { suite.remove() }
        sound.ignoresWrites = true
        desktop.result = .noAnswer
        let model = model()
        model.shown()
        await model.toggle(.muteSound)
        await model.toggle(.darkMode)
        #expect(model.note(.muteSound) == .didNotTake)
        #expect(model.note(.darkMode) == .noAnswer)
        sound.muted["speakers"] = true
        sound.changed?()
        desktop.values[.darkMode] = false
        desktop.changed?()
        #expect(model.reading(.muteSound) == .on && model.note(.muteSound) == nil)
        #expect(model.reading(.darkMode) == .off && model.note(.darkMode) == nil)
    }

    @Test func aChangeThatLandedWithoutAnAnswerLeavesNoNote() async {
        defer { suite.remove() }
        desktop.result = .noAnswer
        desktop.appliesAnyway = true
        let model = model()
        model.shown()
        await model.toggle(.darkMode)
        #expect(model.reading(.darkMode) == .off)
        #expect(model.note(.darkMode) == nil)
    }

    @Test func dontSleepHoldsAndReleases() {
        defer { suite.remove() }
        let model = model()
        model.toggleKeepAwake()
        #expect(sleep.isHeld && model.keepAwake.isOn)
        model.toggleKeepAwake()
        #expect(!sleep.isHeld && !model.keepAwake.isOn)
    }

    /// For the menu: it may have ended by itself while the menu was open, and must not start again.
    @Test func turningDontSleepOffNeverTurnsItOn() {
        defer { suite.remove() }
        let model = model()
        model.turnOffKeepAwake()
        #expect(!sleep.isHeld && !model.keepAwake.isOn)
        model.choose(.hour)
        model.turnOffKeepAwake()
        #expect(!sleep.isHeld && !model.keepAwake.isOn)
        #expect(model.keepAwake.choice == .hour)
    }

    @Test func aChoiceIsRememberedButNotTheSession() {
        defer { suite.remove() }
        model().choose(.hour)
        let next = model()
        #expect(next.keepAwake.choice == .hour)
        #expect(!next.keepAwake.isOn)
    }

    @Test func aHoldThatFailsStaysOff() {
        defer { suite.remove() }
        sleep.fails = true
        let model = model()
        model.toggleKeepAwake()
        #expect(!model.keepAwake.isOn)
        #expect(model.note(.keepAwake) == .didNotTake)
    }

    @Test func theAssertionGoesAtTheEnd() {
        defer { suite.remove() }
        let model = model()
        model.choose(.halfHour)
        clock.now += 1799
        model.expireIfDue()
        #expect(sleep.isHeld)
        clock.now += 1
        model.expireIfDue()
        #expect(!sleep.isHeld && !model.keepAwake.isOn)
    }

    /// A clock set back a day does not stretch Don't Sleep: it holds for the choice, from now.
    @Test func aClockSetBackDoesNotStretchDontSleep() {
        defer { suite.remove() }
        let model = model()
        model.choose(.halfHour)
        clock.now -= 86400
        model.expireIfDue()
        #expect(sleep.isHeld && model.keepAwake.isOn)
        #expect(model.keepAwake.timeLeft(now: clock.now) == 1800)
        #expect(model.keepAwake.end == clock.now + 1800)
        clock.now += 1799
        model.expireIfDue()
        #expect(sleep.isHeld)
        clock.now += 1
        model.expireIfDue()
        #expect(!sleep.isHeld && !model.keepAwake.isOn)
    }

    /// Ten minutes pass, then the clock goes back five: 25 minutes are left, and they are kept.
    @Test func aClockSetBackWithinTheChoiceKeepsWhatIsLeft() {
        defer { suite.remove() }
        let model = model()
        model.choose(.halfHour)
        clock.now += 600
        clock.now -= 300
        model.expireIfDue()
        #expect(sleep.isHeld && model.keepAwake.isOn)
        #expect(model.keepAwake.timeLeft(now: clock.now) == 1500)
    }

    @Test func aClockSetBackDoesNotChangeUntilTurnedOff() {
        defer { suite.remove() }
        let model = model()
        model.toggleKeepAwake()
        clock.now -= 86400
        model.expireIfDue()
        #expect(sleep.isHeld && model.keepAwake.isOn)
        #expect(model.keepAwake.end == nil)
    }

    @Test func stoppingReleases() {
        defer { suite.remove() }
        let model = model()
        model.shown()
        model.choose(.untilOff)
        model.stop()
        #expect(!sleep.isHeld)
        #expect(sound.changed == nil)
    }

    @Test func anActionClosesThePanelFirstAndOutlivesTheTab() async {
        defer { suite.remove() }
        let model = model()
        let task = model.perform(.screenshot)
        model.hidden()
        #expect(log.entries == ["close"])
        await task.value
        #expect(log.entries == ["close", "screenshot"])
    }
}
