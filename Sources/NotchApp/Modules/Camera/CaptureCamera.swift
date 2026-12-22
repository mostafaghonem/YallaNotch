import AVFoundation
import IOKit.audio
import NotchCore
import SwiftUI
import Synchronization

/// The real camera. It records nothing and reads no frames: the session has one video input and
/// preview layers, no outputs and no microphone. Nothing of AVFoundation exists until first use.
final class CaptureCamera: CameraSource {
    var report: ((CameraSwitch.Event) -> Void)?
    private var changed: (([CameraDevice]) -> Void)?
    private var made: CaptureWorker?

    var permission: CameraPermission {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .authorized
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }

    func requestAccess() async {
        _ = await AVCaptureDevice.requestAccess(for: .video)
    }

    func watchDevices(_ changed: @escaping ([CameraDevice]) -> Void) {
        self.changed = changed
        worker.watch()
    }

    func stopWatching() {
        changed = nil
        made?.stopWatching()
    }

    func start(deviceID: String, ticket: Int) {
        worker.start(deviceID: deviceID, ticket: ticket)
    }

    func stop() {
        made?.stop()
    }

    func shutDown() {
        made?.shutDown()
    }

    func makePreview(cornerRadius: CGFloat) -> AnyView {
        let worker = worker
        return AnyView(CameraLayerView(
            cornerRadius: cornerRadius,
            makeLayer: {
                let layer = AVCaptureVideoPreviewLayer(session: worker.session)
                layer.videoGravity = .resizeAspectFill
                return layer
            },
            updateLayer: { Self.mirror($0) },
            dismantleLayer: { worker.detach($0) }))
    }

    /// The layer's connection is made anew with every input, so this is asked on every update.
    private static func mirror(_ layer: CALayer) {
        guard let connection = (layer as? AVCaptureVideoPreviewLayer)?.connection,
            connection.isVideoMirroringSupported
        else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = true
    }

    private var worker: CaptureWorker {
        if let made { return made }
        let new = CaptureWorker(
            report: { [weak self] event in
                DispatchQueue.main.async { self?.report?(event) }
            },
            listed: { [weak self] devices in
                DispatchQueue.main.async { self?.changed?(devices) }
            })
        made = new
        return new
    }
}

/// Everything that touches the session, on one serial queue, so that a stop asked after a start
/// also happens after it. The queue never waits for the main thread.
///
/// `@unchecked Sendable` is safe: the mutable state is only touched on `queue`, the tickets are
/// behind locks, and `session` is otherwise only handed to preview layers, as AVFoundation intends.
private nonisolated final class CaptureWorker: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera.session", qos: .userInitiated)
    /// The ticket of the latest start, nil after a stop. Lets a queued start that is already
    /// overtaken leave the device alone.
    private let wanted = Mutex<Int?>(nil)
    /// The ticket of the start the session is carrying out, which dates its notifications. A late
    /// one from the last camera must not be taken for news of the next.
    private let current = Mutex<Int?>(nil)
    private let report: @Sendable (CameraSwitch.Event) -> Void
    private let listed: @Sendable ([CameraDevice]) -> Void
    private var discovery: AVCaptureDevice.DiscoverySession?
    private var listObservation: NSKeyValueObservation?
    private var deviceObservations: [NSKeyValueObservation] = []
    private var sessionObservers: [any NSObjectProtocol] = []

    init(
        report: @escaping @Sendable (CameraSwitch.Event) -> Void,
        listed: @escaping @Sendable ([CameraDevice]) -> Void
    ) {
        self.report = report
        self.listed = listed
        // macOS gives no reason for an interruption, and has no `isInterrupted`.
        observe(AVCaptureSession.wasInterruptedNotification) { .interrupted(ticket: $0) }
        observe(AVCaptureSession.runtimeErrorNotification) { .failed(ticket: $0) }
    }

    deinit {
        sessionObservers.forEach(NotificationCenter.default.removeObserver)
    }

    func start(deviceID: String, ticket: Int) {
        wanted.withLock { $0 = ticket }
        queue.async { [self] in
            guard isWanted(ticket) else { return }
            release()
            current.withLock { $0 = ticket }
            // Making an input without access would bring up the system's dialog.
            guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
                let device = AVCaptureDevice(uniqueID: deviceID),
                let input = try? AVCaptureDeviceInput(device: device)
            else { return report(.failed(ticket: ticket)) }
            session.beginConfiguration()
            let canAdd = session.canAddInput(input)
            if canAdd { session.addInput(input) }
            session.commitConfiguration()
            guard canAdd else { return report(.failed(ticket: ticket)) }
            guard isWanted(ticket) else { return release() }
            // Blocks until the camera runs or has failed to.
            session.startRunning()
            report(session.isRunning ? .started(ticket: ticket) : .failed(ticket: ticket))
        }
    }

    func stop() {
        wanted.withLock { $0 = nil }
        queue.async { [self] in release() }
    }

    func shutDown() {
        wanted.withLock { $0 = nil }
        let released = DispatchSemaphore(value: 0)
        queue.async { [self] in
            release()
            released.signal()
        }
        // Bounded: the process's exit releases the device in any case.
        _ = released.wait(timeout: .now() + 1)
    }

    /// Takes a preview layer off the session, without holding up the main thread.
    @MainActor
    func detach(_ layer: CALayer) {
        guard let preview = layer as? AVCaptureVideoPreviewLayer else { return }
        // The view is gone, so nothing else touches the layer.
        nonisolated(unsafe) let gone = preview
        queue.async { gone.session = nil }
    }

    func watch() {
        queue.async { [self] in
            guard discovery == nil else { return publish() }
            let new = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                mediaType: .video, position: .unspecified)
            discovery = new
            listObservation = new.observe(\.devices) { @Sendable [weak self] _, _ in
                self?.queue.async { [weak self] in self?.publish() }
            }
            publish()
        }
    }

    func stopWatching() {
        queue.async { [self] in
            listObservation = nil
            deviceObservations = []
            discovery = nil
        }
    }

    private func isWanted(_ ticket: Int) -> Bool {
        wanted.withLock { $0 == ticket }
    }

    /// Stops and lets go of the device, which is what turns its light off.
    private func release() {
        current.withLock { $0 = nil }
        if session.isRunning { session.stopRunning() }
        guard !session.inputs.isEmpty else { return }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.commitConfiguration()
    }

    private func observe(
        _ name: Notification.Name, event: @escaping @Sendable (_ ticket: Int) -> CameraSwitch.Event
    ) {
        let token = NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) {
            @Sendable [weak self] _ in
            guard let self, let ticket = current.withLock({ $0 }) else { return }
            report(event(ticket))
        }
        sessionObservers.append(token)
    }

    private func publish() {
        guard let devices = discovery?.devices else { return }
        // A closed lid or a shut cover suspends a device without removing it.
        deviceObservations = devices.map { device in
            device.observe(\.isSuspended) { @Sendable [weak self] _, _ in
                self?.queue.async { [weak self] in self?.publish() }
            }
        }
        // Without `NSCameraUseContinuityCameraDeviceType` an iPhone has the built-in camera's device
        // type, so it is told apart by `isContinuityCamera`, and by its transport where possible.
        let own = devices.filter { $0.deviceType == .builtInWideAngleCamera && !$0.isContinuityCamera }
        let wired = own.filter { $0.transportType == Int32(kIOAudioDeviceTransportTypeBuiltIn) }
        let builtIn = Set((wired.isEmpty ? own : wired).map(\.uniqueID))
        listed(devices.map { device in
            CameraDevice(
                id: device.uniqueID, name: device.localizedName, isBuiltIn: builtIn.contains(device.uniqueID),
                isContinuity: device.isContinuityCamera, isSuspended: device.isSuspended)
        })
    }
}
