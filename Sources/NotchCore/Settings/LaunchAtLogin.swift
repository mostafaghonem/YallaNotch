import Foundation
import Observation

/// What the system says about the app as a login item.
public enum LoginItemStatus: CaseIterable, Sendable {
    case off, on
    /// Registered, but the user has not allowed it in System Settings.
    case requiresApproval
    case notFound
}

/// The system's side of launching at login.
@MainActor
public protocol LoginItemService {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    func openSystemSettings()
}

/// The launch-at-login switch. It keeps no copy of its own: it shows what the system last said.
@MainActor @Observable
public final class LaunchAtLogin {
    public private(set) var status: LoginItemStatus
    /// Why the last switch did not happen, in the system's words.
    public private(set) var failure: String?
    @ObservationIgnored private let service: any LoginItemService

    public init(service: any LoginItemService) {
        self.service = service
        status = service.status
    }

    public var isOn: Bool { Self.isOn(status) }

    public func refresh() {
        let new = service.status
        guard new != status else { return }
        status = new
        failure = nil
    }

    public func setOn(_ on: Bool) {
        var reason: String?
        do {
            if on {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            reason = error.localizedDescription
        }
        status = service.status
        // An error that left things as asked, such as one that only awaits approval, is none.
        failure = isOn == on ? nil : reason
    }

    public func openSystemSettings() {
        service.openSystemSettings()
    }

    private static func isOn(_ status: LoginItemStatus) -> Bool {
        status == .on || status == .requiresApproval
    }
}
