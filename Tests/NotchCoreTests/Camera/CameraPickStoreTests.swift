import Foundation
import Testing

@testable import NotchCore

struct CameraPickStoreTests {
    @Test func keepsThePick() throws {
        let suite = "camera-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(CameraPickStore(defaults: defaults).deviceID == nil)
        CameraPickStore(defaults: defaults).save("usb")
        #expect(CameraPickStore(defaults: defaults).deviceID == "usb")
    }
}
