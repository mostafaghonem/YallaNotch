import Foundation
import NotchCore

nonisolated enum CalendarAccess: Sendable {
    case notAsked
    /// Denied, restricted or write-only: nothing can be read.
    case denied
    case granted
}

/// Where events come from. Read only.
nonisolated protocol CalendarStore: Sendable {
    /// Never asks the user.
    var access: CalendarAccess { get }
    /// Asks the user, the first time. Only for the Allow button.
    func requestAccess() async
    /// Every event that touches `window`. Empty without access.
    func events(in window: DateInterval) async -> [CalendarEvent]
    /// Yields when events or access may have changed.
    func changes() -> AsyncStream<Void>
}
