import Foundation
import IOKit.pwr_mgt

/// Keeps the display, and with it the Mac, from sleeping while idle. Closing the lid still puts
/// the Mac to sleep.
@MainActor
public protocol SleepBlocking: AnyObject {
    /// Whether it is held now. Holding twice holds once.
    func hold() -> Bool
    func release()
}

/// The power assertion. The system drops it by itself when the process ends.
@MainActor
public final class SleepAssertion: SleepBlocking {
    /// As `pmset -g assertions` shows it.
    private let name: String
    private var id: IOPMAssertionID?

    public init(name: String) {
        self.name = name
    }

    public func hold() -> Bool {
        if id != nil { return true }
        var new = IOPMAssertionID(0)
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &new)
        guard status == kIOReturnSuccess else { return false }
        id = new
        return true
    }

    public func release() {
        if let id { IOPMAssertionRelease(id) }
        id = nil
    }

    isolated deinit {
        release()
    }
}
