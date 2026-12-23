import Foundation

public enum SoundSide: Sendable {
    case output, input
}

/// A default device, and what of it can be set.
public struct SoundDevice: Equatable, Sendable {
    /// The same after a restart, unlike CoreAudio's object number.
    public let id: String
    public let canMute: Bool
    public let canSetVolume: Bool

    public init(id: String, canMute: Bool, canSetVolume: Bool) {
        self.id = id
        self.canMute = canMute
        self.canSetVolume = canSetVolume
    }
}

/// The sound hardware. Writes answer whether the system accepted them, not whether they took.
@MainActor
public protocol SoundSystem: AnyObject {
    func device(_ side: SoundSide) -> SoundDevice?
    func isMuted(_ device: SoundDevice, _ side: SoundSide) -> Bool?
    func setMuted(_ muted: Bool, on device: SoundDevice, _ side: SoundSide) -> Bool
    /// 0 to 1.
    func volume(of device: SoundDevice, _ side: SoundSide) -> Float?
    func setVolume(_ volume: Float, on device: SoundDevice, _ side: SoundSide) -> Bool
    /// Calls `changed` when a default device, its mute or its level changes, until `stopWatching()`.
    func watch(_ changed: @escaping () -> Void)
    func stopWatching()
}

/// The level taken from a microphone without a mute switch, kept for that one device, also over a
/// quit. Zero is never kept, so zero is never brought back.
public struct MicrophoneVolumeStore {
    public static let key = "quickSettings.microphone.volumes"
    /// Used when the level is zero and none is remembered.
    public static let fallback: Float = 0.5
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func volume(for device: String) -> Float? {
        (defaults.dictionary(forKey: Self.key)?[device] as? NSNumber)?.floatValue
    }

    public func remember(_ volume: Float, for device: String) {
        guard volume > SoundMute.silence else { return }
        var volumes = defaults.dictionary(forKey: Self.key) ?? [:]
        volumes[device] = volume
        defaults.set(volumes, forKey: Self.key)
    }
}

/// Mutes the default devices: by their switch, and a microphone without one by its level.
@MainActor
public struct SoundMute {
    /// A level at or under this counts as muted.
    nonisolated static let silence: Float = 0.001

    private let system: any SoundSystem
    private let volumes: MicrophoneVolumeStore

    public init(system: any SoundSystem, volumes: MicrophoneVolumeStore) {
        self.system = system
        self.volumes = volumes
    }

    public func reading(_ side: SoundSide) -> ToggleReading {
        let missing: ToggleReading = .unavailable(side == .output ? .noOutput : .noMicrophone)
        guard let device = system.device(side) else { return missing }
        if device.canMute { return ToggleReading(system.isMuted(device, side)) }
        // An output is not silenced by its level: there the tile would lose the level for good.
        guard side == .input else { return missing }
        guard device.canSetVolume else { return .unavailable(.cannotMute) }
        return ToggleReading(system.volume(of: device, side).map { $0 <= Self.silence })
    }

    /// Whether the system accepted the change. Read back to know that it took.
    public func set(_ muted: Bool, side: SoundSide) -> Bool {
        guard let device = system.device(side) else { return false }
        if device.canMute { return system.setMuted(muted, on: device, side) }
        guard side == .input, device.canSetVolume else { return false }
        let current = system.volume(of: device, side)
        if muted {
            // Kept before it is taken away, and not replaced by the zero of a second mute.
            if let current { volumes.remember(current, for: device.id) }
            return system.setVolume(0, on: device, side)
        }
        if let current, current > Self.silence { return true }
        return system.setVolume(
            volumes.volume(for: device.id) ?? MicrophoneVolumeStore.fallback, on: device, side)
    }
}
