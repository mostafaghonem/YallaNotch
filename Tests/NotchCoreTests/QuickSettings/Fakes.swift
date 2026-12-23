import Foundation

@testable import NotchCore

@MainActor
final class FakeSound: SoundSystem {
    var devices: [SoundSide: SoundDevice] = [
        .output: SoundDevice(id: "speakers", canMute: true, canSetVolume: true),
        .input: SoundDevice(id: "mic", canMute: true, canSetVolume: true),
    ]
    var muted: [String: Bool] = [:]
    var volumes: [String: Float] = [:]
    /// Writes are answered but change nothing.
    var ignoresWrites = false
    var refusesWrites = false
    private(set) var writes: [String] = []
    private(set) var changed: (() -> Void)?

    func device(_ side: SoundSide) -> SoundDevice? { devices[side] }
    func isMuted(_ device: SoundDevice, _ side: SoundSide) -> Bool? { muted[device.id] ?? false }
    func volume(of device: SoundDevice, _ side: SoundSide) -> Float? { volumes[device.id] ?? 0.8 }

    func setMuted(_ muted: Bool, on device: SoundDevice, _ side: SoundSide) -> Bool {
        writes.append("mute \(device.id) \(muted)")
        guard !refusesWrites else { return false }
        if !ignoresWrites { self.muted[device.id] = muted }
        return true
    }

    func setVolume(_ volume: Float, on device: SoundDevice, _ side: SoundSide) -> Bool {
        writes.append("volume \(device.id) \(volume)")
        guard !refusesWrites else { return false }
        if !ignoresWrites { volumes[device.id] = volume }
        return true
    }

    func watch(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}

@MainActor
final class FakeDesktop: DesktopSettings {
    var values: [DesktopSetting: Bool] = [.darkMode: true, .dockAutohide: false]
    var permissionValue = AutomationPermission.granted
    var result = SendResult.sent
    var ignoresWrites = false
    /// The change lands although no answer says so.
    var appliesAnyway = false
    private(set) var sent: [String] = []
    private(set) var changed: (() -> Void)?

    func value(_ setting: DesktopSetting) -> Bool? { values[setting] }
    func permission() async -> AutomationPermission { permissionValue }

    func set(_ setting: DesktopSetting, to value: Bool) async -> SendResult {
        sent.append("\(setting) \(value)")
        if (result == .sent && !ignoresWrites) || appliesAnyway { values[setting] = value }
        return result
    }

    func watch(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}

@MainActor
final class FakeSleep: SleepBlocking {
    var fails = false
    private(set) var isHeld = false

    func hold() -> Bool {
        if !fails { isHeld = true }
        return !fails
    }

    func release() { isHeld = false }
}

/// A suite of defaults of its own, empty, and removed by `remove()`.
struct TestDefaults {
    let name = "notch.tests.quicksettings.\(UUID().uuidString)"
    var defaults: UserDefaults { UserDefaults(suiteName: name)! }
    func remove() { UserDefaults.standard.removePersistentDomain(forName: name) }
}
