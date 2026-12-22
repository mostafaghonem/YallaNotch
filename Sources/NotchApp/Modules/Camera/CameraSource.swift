import NotchCore
import SwiftUI

/// The camera hardware, behind a seam so that snapshots never touch it. `CaptureCamera` is the
/// real one.
protocol CameraSource: AnyObject {
    var permission: CameraPermission { get }
    /// May show the system's permission dialog.
    func requestAccess() async
    /// Lists the cameras now and after every change, until `stopWatching()`.
    func watchDevices(_ changed: @escaping ([CameraDevice]) -> Void)
    func stopWatching()
    /// Told how each start went, with the start's ticket.
    var report: ((CameraSwitch.Event) -> Void)? { get set }
    /// `start` and `stop` are carried out in the order asked.
    func start(deviceID: String, ticket: Int)
    func stop()
    /// Stops, and returns once the camera is released or after a moment, for quitting.
    func shutDown()
    /// The live picture of the running camera, mirrored, filling its frame.
    func makePreview(cornerRadius: CGFloat) -> AnyView
}
