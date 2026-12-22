import Foundation
import Testing

@testable import NotchCore

@MainActor
struct PrayerSettingsTests {
    private func defaults() -> UserDefaults {
        let name = "prayer-settings-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func startsInCairoWithTheEgyptianMethod() {
        let settings = AppSettings(defaults: defaults())
        #expect(settings.prayerCity == .cairo)
        #expect(settings.prayerMethod == .egyptian)
        #expect(settings.asrRule == .standard)
        #expect(settings.prayerPill == .last30)
        #expect(settings.prayerSound == .standard)
    }

    @Test func keepsTheChoices() {
        let defaults = defaults()
        let settings = AppSettings(defaults: defaults)
        settings.prayerCity = PrayerCity.city(id: "london") ?? .cairo
        settings.prayerMethod = .karachi
        settings.asrRule = .hanafi
        settings.prayerPill = .always
        settings.prayerSound = .file(bookmark: Data([1, 2]), name: "a.mp3")
        let again = AppSettings(defaults: defaults)
        #expect(again.prayerCity.id == "london")
        #expect(again.prayerMethod == .karachi)
        #expect(again.asrRule == .hanafi)
        #expect(again.prayerPill == .always)
        #expect(again.prayerSound == .file(bookmark: Data([1, 2]), name: "a.mp3"))
        again.prayerSound = .silent
        #expect(AppSettings(defaults: defaults).prayerSound == .silent)
    }

    @Test func unknownValuesFallBack() {
        let defaults = defaults()
        for key in ["city", "method", "asr", "pill", "sound"] {
            defaults.set("nonsense", forKey: "settings.prayer.\(key)")
        }
        let settings = AppSettings(defaults: defaults)
        #expect(settings.prayerCity == .cairo)
        #expect(settings.prayerMethod == .egyptian)
        #expect(settings.asrRule == .standard)
        #expect(settings.prayerPill == .last30)
        #expect(settings.prayerSound == .standard)
        // A file with no bookmark is not a file.
        defaults.set("file", forKey: "settings.prayer.sound")
        #expect(AppSettings(defaults: defaults).prayerSound == .standard)
    }
}
