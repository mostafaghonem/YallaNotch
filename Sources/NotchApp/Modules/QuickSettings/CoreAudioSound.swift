import CoreAudio
import Foundation
import NotchCore

/// The default sound devices through CoreAudio. Nothing is listened to outside `watch`.
final class CoreAudioSound: SoundSystem {
    private struct Listener {
        let object: AudioObjectID
        var address: AudioObjectPropertyAddress
    }

    private var changed: (() -> Void)?
    private var listeners: [Listener] = []
    private var relay: UnsafeMutableRawPointer?

    func device(_ side: SoundSide) -> SoundDevice? {
        guard let object = defaultDevice(side), let uid = uid(of: object) else { return nil }
        return SoundDevice(
            id: uid,
            canMute: !elements(of: object, kAudioDevicePropertyMute, side).isEmpty,
            canSetVolume: !elements(of: object, kAudioDevicePropertyVolumeScalar, side).isEmpty)
    }

    func isMuted(_ device: SoundDevice, _ side: SoundSide) -> Bool? {
        guard let object = object(for: device, side) else { return nil }
        let values = elements(of: object, kAudioDevicePropertyMute, side).compactMap {
            read(UInt32(0), object, address(kAudioDevicePropertyMute, side, $0))
        }
        return values.isEmpty ? nil : values.allSatisfy { $0 != 0 }
    }

    func setMuted(_ muted: Bool, on device: SoundDevice, _ side: SoundSide) -> Bool {
        write(UInt32(muted ? 1 : 0), kAudioDevicePropertyMute, device, side)
    }

    func volume(of device: SoundDevice, _ side: SoundSide) -> Float? {
        guard let object = object(for: device, side) else { return nil }
        // The loudest channel: silent only when all of them are.
        return elements(of: object, kAudioDevicePropertyVolumeScalar, side).compactMap {
            read(Float32(0), object, address(kAudioDevicePropertyVolumeScalar, side, $0))
        }.max()
    }

    func setVolume(_ volume: Float, on device: SoundDevice, _ side: SoundSide) -> Bool {
        write(Float32(volume), kAudioDevicePropertyVolumeScalar, device, side)
    }

    // MARK: Listening

    func watch(_ changed: @escaping () -> Void) {
        stopWatching()
        self.changed = changed
        // Retained once and never released: a callback already on its way on CoreAudio's thread
        // may arrive after its listener is removed.
        if relay == nil {
            let new = SoundRelay { @Sendable [weak self] in
                Task { @MainActor in self?.somethingChanged() }
            }
            relay = Unmanaged.passRetained(new).toOpaque()
        }
        listen()
    }

    func stopWatching() {
        unlisten()
        changed = nil
    }

    private func somethingChanged() {
        guard changed != nil else { return }
        // The default device may be another one now.
        unlisten()
        listen()
        changed?()
    }

    private func listen() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        for side in [SoundSide.output, .input] {
            let selector =
                side == .output
                ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
            add(system, global(selector))
            guard let object = defaultDevice(side) else { continue }
            for selector in [kAudioDevicePropertyMute, kAudioDevicePropertyVolumeScalar] {
                for element in elements(of: object, selector, side) {
                    add(object, address(selector, side, element))
                }
            }
        }
    }

    private func add(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) {
        var address = address
        guard AudioObjectAddPropertyListener(object, &address, soundChanged, relay) == noErr else { return }
        listeners.append(Listener(object: object, address: address))
    }

    private func unlisten() {
        for var listener in listeners {
            AudioObjectRemovePropertyListener(listener.object, &listener.address, soundChanged, relay)
        }
        listeners = []
    }

    // MARK: Properties

    private func global(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
    }

    private func address(
        _ selector: AudioObjectPropertySelector, _ side: SoundSide, _ element: AudioObjectPropertyElement
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: side == .output ? kAudioDevicePropertyScopeOutput : kAudioDevicePropertyScopeInput,
            mElement: element)
    }

    /// One value of a fixed size. `value` gives the type and is overwritten.
    private func read<Value: BitwiseCopyable>(
        _ value: Value, _ object: AudioObjectID, _ address: AudioObjectPropertyAddress
    ) -> Value? {
        var address = address
        var value = value
        var size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutableBytes(of: &value) { bytes in
            bytes.baseAddress.map { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) }
        }
        return status == noErr ? value : nil
    }

    private func write<Value: BitwiseCopyable>(
        _ value: Value, _ selector: AudioObjectPropertySelector, _ device: SoundDevice, _ side: SoundSide
    ) -> Bool {
        guard let object = object(for: device, side) else { return false }
        let elements = elements(of: object, selector, side)
        var accepted = !elements.isEmpty
        for element in elements {
            var address = address(selector, side, element)
            var value = value
            let size = UInt32(MemoryLayout<Value>.size)
            let status = withUnsafeBytes(of: &value) { bytes in
                bytes.baseAddress.map { AudioObjectSetPropertyData(object, &address, 0, nil, size, $0) }
            }
            if status != noErr { accepted = false }
        }
        return accepted
    }

    /// Where the property can be set: the device's main element, or else its first two channels.
    private func elements(
        of object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ side: SoundSide
    ) -> [AudioObjectPropertyElement] {
        func isSettable(_ element: AudioObjectPropertyElement) -> Bool {
            var address = address(selector, side, element)
            guard AudioObjectHasProperty(object, &address) else { return false }
            var settable = DarwinBoolean(false)
            return AudioObjectIsPropertySettable(object, &address, &settable) == noErr && settable.boolValue
        }
        if isSettable(kAudioObjectPropertyElementMain) { return [kAudioObjectPropertyElementMain] }
        return [1, 2].filter(isSettable)
    }

    private func defaultDevice(_ side: SoundSide) -> AudioObjectID? {
        let selector =
            side == .output
            ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
        let object = read(AudioObjectID(0), AudioObjectID(kAudioObjectSystemObject), global(selector))
        return object == kAudioObjectUnknown ? nil : object
    }

    /// The default device, only while it is still the one asked about.
    private func object(for device: SoundDevice, _ side: SoundSide) -> AudioObjectID? {
        guard let object = defaultDevice(side), uid(of: object) == device.id else { return nil }
        return object
    }

    private func uid(of object: AudioObjectID) -> String? {
        var address = global(kAudioDevicePropertyDeviceUID)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        // The caller owns the string.
        return value.map { $0.takeRetainedValue() as String }
    }
}

/// What CoreAudio's callback is given.
private nonisolated final class SoundRelay: Sendable {
    let changed: @Sendable () -> Void

    init(changed: @escaping @Sendable () -> Void) {
        self.changed = changed
    }
}

/// CoreAudio calls this on a thread of its own.
private nonisolated func soundChanged(
    _: AudioObjectID, _: UInt32, _: UnsafePointer<AudioObjectPropertyAddress>,
    _ context: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let context else { return noErr }
    Unmanaged<SoundRelay>.fromOpaque(context).takeUnretainedValue().changed()
    return noErr
}
