import Foundation

public enum DesktopSetting: Sendable {
    case darkMode, dockAutohide
}

/// How a request to System Events went.
public enum SendResult: Equatable, Sendable {
    case sent, refused, noAnswer, failed
}

/// Whether System Events may be controlled, as far as macOS says without asking the user.
public enum AutomationPermission: Equatable, Sendable {
    case granted, refused, willAsk
    /// System Events is not running, or the check failed.
    case unknown
}

/// Dark mode and the Dock. Reading asks nobody; setting goes through System Events.
@MainActor
public protocol DesktopSettings: AnyObject {
    func value(_ setting: DesktopSetting) -> Bool?
    /// Never shows macOS's question.
    func permission() async -> AutomationPermission
    /// The first use makes macOS ask.
    func set(_ setting: DesktopSetting, to value: Bool) async -> SendResult
    /// Calls `changed` when a setting changes, until `stopWatching()`.
    func watch(_ changed: @escaping () -> Void)
    func stopWatching()
}

/// The Apple events for System Events, built here and sent elsewhere. The four-character codes are
/// those of its scripting dictionary, `SystemEvents.sdef`.
public enum SystemEvents {
    public static let bundleIdentifier = "com.apple.systemevents"

    /// `set <property> of <preferences> to <value>`.
    public static func event(_ setting: DesktopSetting, value: Bool) -> NSAppleEventDescriptor {
        // `appearance preferences` and `dark mode`, or `dock preferences` and `autohide`.
        let (preferences, property) =
            switch setting {
            case .darkMode: ("aprp", "thme")
            case .dockAutohide: ("dpas", "dahd")
            }
        let event = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code("setd"),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(
            specifier(property, of: specifier(preferences, of: .null())), forKeyword: code("----"))
        event.setParam(NSAppleEventDescriptor(boolean: value), forKeyword: code("data"))
        return event
    }

    public static func result(of status: OSStatus) -> SendResult {
        switch status {
        case noErr: .sent
        case OSStatus(errAEEventNotPermitted): .refused
        case OSStatus(errAETimeout): .noAnswer
        default: .failed
        }
    }

    public static func permission(of status: OSStatus) -> AutomationPermission {
        switch status {
        case noErr: .granted
        case OSStatus(errAEEventNotPermitted): .refused
        case OSStatus(errAEEventWouldRequireUserConsent): .willAsk
        default: .unknown
        }
    }

    /// The property `property` of `container`.
    private static func specifier(
        _ property: String, of container: NSAppleEventDescriptor
    ) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: code("want"))
        record.setDescriptor(container, forKeyword: code("from"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: code("form"))
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(property)), forKeyword: code("seld"))
        // A record can always be read as an object specifier.
        return record.coerce(toDescriptorType: code("obj ")) ?? record
    }

    private static func code(_ text: String) -> FourCharCode {
        text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) }
    }
}
