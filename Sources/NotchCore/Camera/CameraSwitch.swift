public enum CameraPermission: Equatable, Sendable {
    case notDetermined, authorized, denied, restricted
}

public struct CameraDevice: Equatable, Sendable, Identifiable {
    public let id: String
    /// As the system gives it.
    public let name: String
    /// The Mac's own camera.
    public let isBuiltIn: Bool
    /// An iPhone.
    public let isContinuity: Bool
    /// The device refuses to capture: a closed lid or a shut cover.
    public let isSuspended: Bool

    public init(id: String, name: String, isBuiltIn: Bool, isContinuity: Bool, isSuspended: Bool = false) {
        self.id = id
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.isContinuity = isContinuity
        self.isSuspended = isSuspended
    }
}

/// Why a camera that should be running is not.
public enum CameraTrouble: Equatable, Sendable {
    case disconnected, interrupted, failed
}

/// What the camera tab shows.
public enum CameraState: Equatable, Sendable {
    /// Not on screen, or the Mac is away.
    case off
    case needsAccess, denied, restricted
    /// The list of cameras has not arrived.
    case looking
    case noCamera
    /// There are cameras, but none that may be used unasked.
    case chooseCamera
    case suspended
    case starting, running
    case lost(CameraTrouble)
}

public enum CameraCommand: Equatable, Sendable {
    /// Runs this camera. The session's news about it carries the same ticket.
    case start(deviceID: String, ticket: Int)
    /// Stops and releases the camera.
    case stop
}

/// Decides when the camera runs. Events go in, and out comes what to tell the session, which must
/// carry the commands out in order. News from a start that is no longer wanted is ignored.
public struct CameraSwitch: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        /// The tab came on screen, with the permission as read just now.
        case shown(CameraPermission)
        case hidden
        case permission(CameraPermission)
        case devices([CameraDevice])
        case picked(String)
        case retry
        case slept, woke, displaySlept, displayWoke, sessionResigned, sessionBecameActive
        case screenLocked, screenUnlocked
        case started(ticket: Int)
        case failed(ticket: Int)
        case interrupted(ticket: Int)
    }

    public private(set) var isTabVisible = false
    public private(set) var permission = CameraPermission.notDetermined
    /// Nil until listed. Only followed while the tab is on screen.
    public private(set) var devices: [CameraDevice]?
    public private(set) var pickedID: String?
    public private(set) var ticket = 0
    private var isAsleep = false
    private var isDisplayAsleep = false
    private var isSessionAway = false
    private var isScreenLocked = false
    /// The camera the session was last told to run.
    private var activeID: String?
    private var hasStarted = false
    private var trouble: CameraTrouble?
    /// The camera that was in use when the trouble came.
    private var lostID: String?

    public init(pickedID: String? = nil) {
        self.pickedID = pickedID
    }

    /// The camera to use: the picked one if it is there, else the Mac's own. No other camera, an
    /// iPhone least of all, is used without being picked.
    public static func device(in devices: [CameraDevice], picked: String?) -> CameraDevice? {
        devices.first { $0.id == picked } ?? devices.first { $0.isBuiltIn && !$0.isContinuity }
    }

    public var selected: CameraDevice? {
        Self.device(in: devices ?? [], picked: pickedID)
    }

    public var state: CameraState {
        guard isTabVisible else { return .off }
        switch permission {
        case .notDetermined: return .needsAccess
        case .denied: return .denied
        case .restricted: return .restricted
        case .authorized: break
        }
        if isAway { return .off }
        if let trouble { return .lost(trouble) }
        guard let devices else { return .looking }
        if devices.isEmpty { return .noCamera }
        guard let selected else { return .chooseCamera }
        if selected.isSuspended { return .suspended }
        return hasStarted ? .running : .starting
    }

    public var showsPicker: Bool {
        guard isTabVisible, permission == .authorized, !isAway, let devices else { return false }
        return devices.count > 1 || (!devices.isEmpty && selected == nil)
    }

    private var isAway: Bool { isAsleep || isDisplayAsleep || isSessionAway || isScreenLocked }

    public mutating func handle(_ event: Event) -> CameraCommand? {
        switch event {
        case .shown(let permission):
            isTabVisible = true
            self.permission = permission
            // Only a click shows this tab, so the screen is unlocked. The unlock notification is
            // undocumented, and may never have come.
            isScreenLocked = false
        case .hidden:
            isTabVisible = false
            devices = nil
            trouble = nil
        case .permission(let permission):
            self.permission = permission
        case .devices(let new):
            guard isTabVisible else { break }
            devices = new
            if let id = activeID ?? (trouble == nil ? nil : lostID), !new.contains(where: { $0.id == id }) {
                // Unplugging may first show as a failure of the session.
                lose(.disconnected, id)
            } else if trouble == .disconnected, new.contains(where: { $0.id == lostID }), selected?.id == lostID {
                trouble = nil
            } else if new.contains(where: { $0.id == lostID && $0.isSuspended }) {
                // The session may tell of a closed lid before the device does.
                forgetSessionTrouble()
            }
        case .picked(let id):
            pickedID = id
            trouble = nil
        case .retry:
            trouble = nil
        case .slept:
            isAsleep = true
            forgetSessionTrouble()
        case .woke: isAsleep = false
        case .displaySlept:
            isDisplayAsleep = true
            forgetSessionTrouble()
        case .displayWoke: isDisplayAsleep = false
        case .sessionResigned:
            isSessionAway = true
            forgetSessionTrouble()
        case .sessionBecameActive: isSessionAway = false
        case .screenLocked:
            isScreenLocked = true
            forgetSessionTrouble()
        case .screenUnlocked: isScreenLocked = false
        case .started(let ticket):
            if ticket == self.ticket, activeID != nil { hasStarted = true }
        case .failed(let ticket):
            if ticket == self.ticket, let activeID { lose(.failed, activeID) }
        case .interrupted(let ticket):
            if ticket == self.ticket, let activeID { lose(.interrupted, activeID) }
        }
        return reconcile()
    }

    /// For when the session's trouble has a cause that ends by itself. An unplugged camera stays lost.
    private mutating func forgetSessionTrouble() {
        if trouble != .disconnected { trouble = nil }
    }

    private mutating func lose(_ why: CameraTrouble, _ deviceID: String) {
        trouble = why
        lostID = deviceID
    }

    private mutating func reconcile() -> CameraCommand? {
        let wanted: String? =
            switch state {
            case .starting, .running: selected?.id
            default: nil
            }
        guard wanted != activeID else { return nil }
        activeID = wanted
        hasStarted = false
        guard let wanted else { return .stop }
        ticket += 1
        return .start(deviceID: wanted, ticket: ticket)
    }
}
