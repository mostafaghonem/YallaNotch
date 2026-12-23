#if DEBUG
import NotchCore
import SwiftUI

/// A Mac made up for the pictures: nothing of the real one is read or changed.
private final class PretendMac: SoundSystem, DesktopSettings, SleepBlocking, QuickActions {
    var devices: [SoundSide: SoundDevice] = [
        .output: SoundDevice(id: "speakers", canMute: true, canSetVolume: true),
        .input: SoundDevice(id: "microphone", canMute: true, canSetVolume: true),
    ]
    var muted: Set<SoundSide> = []
    var settings: Set<DesktopSetting> = []
    var refuses = false

    func device(_ side: SoundSide) -> SoundDevice? { devices[side] }
    func isMuted(_ device: SoundDevice, _ side: SoundSide) -> Bool? { muted.contains(side) }
    /// Accepted and not carried out, for a change that did not take.
    func setMuted(_ muted: Bool, on device: SoundDevice, _ side: SoundSide) -> Bool { true }
    func volume(of device: SoundDevice, _ side: SoundSide) -> Float? { 0.5 }
    func setVolume(_ volume: Float, on device: SoundDevice, _ side: SoundSide) -> Bool { true }
    func value(_ setting: DesktopSetting) -> Bool? { settings.contains(setting) }
    func permission() async -> AutomationPermission { refuses ? .refused : .granted }
    func set(_ setting: DesktopSetting, to value: Bool) async -> SendResult { .failed }
    func watch(_ changed: @escaping () -> Void) {}
    func stopWatching() {}
    func hold() -> Bool { true }
    func release() {}
    func run(_ action: QuickAction) {}
}

private final class PretendClock {
    var now = SnapshotScene.date
}

extension QuickSettingsModule {
    /// The module on a pretend Mac, so that Don't Sleep keeps nothing awake. When on, it was
    /// chosen 18 minutes before `now`, for an hour.
    static func fixture(context: ModuleContext, now: Date, isKeepingAwake: Bool) -> QuickSettingsModule {
        let mac = PretendMac()
        let clock = PretendClock()
        let module = QuickSettingsModule(
            context: context, sound: mac, desktop: mac, sleep: mac, actions: mac, defaults: BlankDefaults(),
            fixedDate: now, now: { clock.now }, pause: { _ in }, openURL: { _ in })
        clock.now = now - 18 * 60
        if isKeepingAwake { module.model.choose(.hour) }
        clock.now = now
        return module
    }
}

extension QuickSettingsModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func module(_ mac: PretendMac = PretendMac(), clock: PretendClock? = nil) -> QuickSettingsModule {
            let module = QuickSettingsModule(
                context: context, sound: mac, desktop: mac, sleep: mac, actions: mac,
                defaults: BlankDefaults(), fixedDate: SnapshotScene.date,
                now: clock.map { clock in { clock.now } }, pause: { _ in }, openURL: { _ in })
            module.model.shown()
            return module
        }
        /// Clicks, and lets the main queue run until they are carried out.
        func click(_ tiles: [QuickTile], on module: QuickSettingsModule) {
            for tile in tiles {
                Task { await module.model.toggle(tile) }
            }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        /// Don't Sleep, turned on 18 minutes before the picture's time: 42 minutes of an hour are left.
        func keepingAwake(_ mac: PretendMac = PretendMac()) -> QuickSettingsModule {
            let clock = PretendClock()
            clock.now = SnapshotScene.date - 18 * 60
            let module = module(mac, clock: clock)
            module.model.choose(.hour)
            clock.now = SnapshotScene.date
            return module
        }
        func scene(_ module: QuickSettingsModule, with others: [any NotchModule] = []) -> AnyView {
            let home = HomeModule(context: context, features: [module], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(
                context: context, modules: [home, module] + others, tab: .quickSettings)
        }

        let several = PretendMac()
        several.muted = [.output, .input]
        several.settings = [.darkMode, .dockAutohide]

        let untilOff = module()
        untilOff.model.toggleKeepAwake()
        let choosing = keepingAwake()
        choosing.showsChoices = true
        let choosingOff = module()
        choosingOff.showsChoices = true

        let refusing = PretendMac()
        refusing.refuses = true
        let refused = module(refusing)
        click([.darkMode, .hideDock], on: refused)

        let noDevices = PretendMac()
        noDevices.devices = [:]

        let stubborn = module()
        click([.muteSound, .hideDock], on: stubborn)

        let battery = BatteryModule(context: context)
        battery.update(
            BatteryState(percent: 82, isPluggedIn: false, isCharging: false, isCharged: false),
            now: SnapshotScene.date)

        return [
            ("quick-off", scene(module())),
            ("quick-on", scene(keepingAwake(several))),
            ("quick-keep-awake", scene(keepingAwake())),
            ("quick-until-off", scene(untilOff)),
            ("quick-choices", scene(choosing)),
            ("quick-choices-off", scene(choosingOff)),
            ("quick-refused", scene(refused)),
            ("quick-no-devices", scene(module(noDevices))),
            ("quick-did-not-take", scene(stubborn)),
            ("quick-header-battery", scene(keepingAwake(), with: [battery])),
        ]
    }
}
#endif
