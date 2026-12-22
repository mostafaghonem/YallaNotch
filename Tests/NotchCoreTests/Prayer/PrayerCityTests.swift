import Foundation
import Testing

@testable import NotchCore

/// The repository root, found from this file so that the strings can be read in place.
private let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func cityStrings(_ language: String) throws -> [String: String] {
    let url = repoRoot.appending(path: "Resources/\(language).lproj/Cities.strings")
    let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), options: [], format: nil)
    return plist as? [String: String] ?? [:]
}

struct PrayerCityTests {
    @Test func idsAreUnique() {
        let ids = PrayerCity.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func cityLookupFindsKnownIdsAndNotUnknownOnes() {
        #expect(PrayerCity.city(id: "cairo") == PrayerCity.cairo)
        #expect(PrayerCity.city(id: "atlantis") == nil)
    }

    @Test(arguments: PrayerCity.all)
    func timeZoneExistsForEveryCity(city: PrayerCity) {
        #expect(TimeZone(identifier: city.timeZoneID) != nil, "\(city.id) has no time zone \(city.timeZoneID)")
    }

    @Test func everyCityHasANameInEnglishAndArabic() throws {
        let english = try cityStrings("en")
        let arabic = try cityStrings("ar")
        for city in PrayerCity.all {
            let key = "city.\(city.id)"
            #expect(english[key] != nil, "\(key) missing in en")
            #expect(arabic[key] != nil, "\(key) missing in ar")
        }
    }
}
