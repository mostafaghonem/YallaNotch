import Foundation
import Testing

@testable import NotchCore

@MainActor
struct SoundMuteTests {
    private let sound = FakeSound()
    private let suite = TestDefaults()
    private var mute: SoundMute { SoundMute(system: sound, volumes: MicrophoneVolumeStore(defaults: suite.defaults)) }
    private var noSwitch: SoundDevice { SoundDevice(id: "usb", canMute: false, canSetVolume: true) }

    @Test func readsTheMuteSwitch() {
        defer { suite.remove() }
        #expect(mute.reading(.output) == .off)
        sound.muted["speakers"] = true
        #expect(mute.reading(.output) == .on)
    }

    @Test func saysWhatIsMissing() {
        defer { suite.remove() }
        sound.devices = [:]
        #expect(mute.reading(.output) == .unavailable(.noOutput))
        #expect(mute.reading(.input) == .unavailable(.noMicrophone))
    }

    @Test func anOutputWithoutASwitchCannotBeMuted() {
        defer { suite.remove() }
        sound.devices[.output] = noSwitch
        #expect(mute.reading(.output) == .unavailable(.noOutput))
    }

    @Test func aMicrophoneWithNeitherSwitchNorLevelIsUnavailable() {
        defer { suite.remove() }
        sound.devices[.input] = SoundDevice(id: "x", canMute: false, canSetVolume: false)
        #expect(mute.reading(.input) == .unavailable(.cannotMute))
    }

    @Test func aSwitchIsUsedAndTheLevelLeftAlone() {
        defer { suite.remove() }
        #expect(mute.set(true, side: .input))
        #expect(sound.writes == ["mute mic true"])
    }

    @Test func withoutASwitchTheLevelGoesToZeroAndComesBack() {
        defer { suite.remove() }
        sound.devices[.input] = noSwitch
        sound.volumes["usb"] = 0.6
        #expect(mute.set(true, side: .input))
        #expect(mute.reading(.input) == .on)
        #expect(mute.set(false, side: .input))
        #expect(sound.volumes["usb"] == 0.6)
        #expect(mute.reading(.input) == .off)
    }

    /// A second mute, or one after a quit, must not remember the zero.
    @Test func mutingTwiceKeepsTheFirstLevel() {
        defer { suite.remove() }
        sound.devices[.input] = noSwitch
        sound.volumes["usb"] = 0.6
        #expect(mute.set(true, side: .input))
        #expect(mute.set(true, side: .input))
        #expect(mute.set(false, side: .input))
        #expect(sound.volumes["usb"] == 0.6)
    }

    @Test func theLevelIsStoredForThatOneDevice() {
        defer { suite.remove() }
        let store = MicrophoneVolumeStore(defaults: suite.defaults)
        store.remember(0.4, for: "a")
        store.remember(0, for: "b")
        #expect(MicrophoneVolumeStore(defaults: suite.defaults).volume(for: "a") == 0.4)
        #expect(store.volume(for: "b") == nil)
    }

    @Test func withNothingRememberedItNeverBringsBackZero() {
        defer { suite.remove() }
        sound.devices[.input] = noSwitch
        sound.volumes["usb"] = 0
        #expect(mute.set(false, side: .input))
        #expect(sound.volumes["usb"] == MicrophoneVolumeStore.fallback)
    }

    @Test func anotherDeviceIsShownAsItIs() {
        defer { suite.remove() }
        sound.devices[.input] = noSwitch
        #expect(mute.set(true, side: .input))
        sound.devices[.input] = SoundDevice(id: "other", canMute: false, canSetVolume: true)
        #expect(mute.reading(.input) == .off)
    }

    @Test func noDeviceCannotBeSet() {
        defer { suite.remove() }
        sound.devices = [:]
        #expect(!mute.set(true, side: .input))
        #expect(sound.writes.isEmpty)
    }
}
