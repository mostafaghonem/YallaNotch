import AppKit
import NotchCore
import Observation
import SwiftUI

/// The camera as a mirror, on only while its tab is on screen. `CameraSwitch` decides; this
/// carries the decisions out.
@Observable
final class CameraModule: NotchModule {
    let id = ModuleID.camera
    let tab: ModuleTab? = ModuleTab(symbol: "web.camera", titleKey: "tab.title", table: "Camera")
    private(set) var camera: CameraSwitch
    private(set) var isRequestingAccess = false

    @ObservationIgnored let l10n: L10n
    @ObservationIgnored private let setPinned: (Bool) -> Void
    @ObservationIgnored private let source: any CameraSource
    @ObservationIgnored private let store: CameraPickStore
    @ObservationIgnored private let openURL: (URL) -> Void
    @ObservationIgnored private var observers: [Task<Void, Never>] = []

    init(
        context: ModuleContext, source: (any CameraSource)? = nil, defaults: UserDefaults = .standard,
        openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }
    ) {
        l10n = context.l10n
        setPinned = context.setPinned
        self.source = source ?? CaptureCamera()
        store = CameraPickStore(defaults: defaults)
        self.openURL = openURL
        camera = CameraSwitch(pickedID: store.deviceID)
        self.source.report = { [weak self] in self?.send($0) }
    }

    func makeTabView() -> AnyView {
        AnyView(CameraTabView(module: self))
    }

    /// Listens for the Mac going away and coming back. Nothing else happens until the tab is shown.
    func start() {
        guard observers.isEmpty else { return }
        observe(NSWorkspace.willSleepNotification, .slept)
        observe(NSWorkspace.didWakeNotification, .woke)
        observe(NSWorkspace.screensDidSleepNotification, .displaySlept)
        observe(NSWorkspace.screensDidWakeNotification, .displayWoke)
        observe(NSWorkspace.sessionDidResignActiveNotification, .sessionResigned)
        observe(NSWorkspace.sessionDidBecomeActiveNotification, .sessionBecameActive)
    }

    func stop() {
        observers.forEach { $0.cancel() }
        observers = []
        tabVisibilityChanged(false)
        source.shutDown()
    }

    func tabVisibilityChanged(_ visible: Bool) {
        if visible {
            // Read anew each time: it may have changed in System Settings.
            send(.shown(source.permission))
            watchDevices()
        } else {
            setPinned(false)
            source.stopWatching()
            send(.hidden)
        }
    }

    /// Asks for access. The surface is held open while the system's dialog is up, which takes the
    /// pointer away from it.
    func allowAccess() {
        guard !isRequestingAccess else { return }
        isRequestingAccess = true
        setPinned(true)
        Task {
            await source.requestAccess()
            isRequestingAccess = false
            setPinned(false)
            send(.permission(source.permission))
            watchDevices()
        }
    }

    func pick(_ deviceID: String) {
        store.save(deviceID)
        send(.picked(deviceID))
    }

    func retry() {
        send(.retry)
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")
        else { return }
        openURL(url)
    }

    func preview(cornerRadius: CGFloat) -> AnyView {
        source.makePreview(cornerRadius: cornerRadius)
    }

    private func watchDevices() {
        guard camera.isTabVisible, camera.permission == .authorized else { return }
        source.watchDevices { [weak self] in self?.send(.devices($0)) }
    }

    private func send(_ event: CameraSwitch.Event) {
        var next = camera
        let command = next.handle(event)
        // Stored first: the source may answer at once.
        if next != camera { camera = next }
        switch command {
        case .start(let deviceID, let ticket): source.start(deviceID: deviceID, ticket: ticket)
        case .stop: source.stop()
        case nil: break
        }
    }

    private func observe(_ name: Notification.Name, _ event: CameraSwitch.Event) {
        let notifications = NSWorkspace.shared.notificationCenter.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let self else { return }
                send(event)
            }
        })
    }
}
