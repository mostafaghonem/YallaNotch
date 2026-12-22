import Foundation
import Testing

@testable import NotchCore

/// Keeps strings in memory, so that a test leaves no preferences file. Used by one test at a time.
private final class MemoryDefaults: UserDefaults {
    private var values: [String: String] = [:]
    override func string(forKey defaultName: String) -> String? { values[defaultName] }
    override func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value as? String }
}

struct CameraPickStoreTests {
    @Test func keepsThePick() {
        let defaults = MemoryDefaults()
        #expect(CameraPickStore(defaults: defaults).deviceID == nil)
        CameraPickStore(defaults: defaults).save("usb")
        #expect(CameraPickStore(defaults: defaults).deviceID == "usb")
    }
}
