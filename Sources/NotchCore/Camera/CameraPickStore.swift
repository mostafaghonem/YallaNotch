import Foundation

/// The picked camera between launches.
public struct CameraPickStore {
    public static let key = "camera.deviceID"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var deviceID: String? {
        defaults.string(forKey: Self.key)
    }

    public func save(_ deviceID: String) {
        defaults.set(deviceID, forKey: Self.key)
    }
}
