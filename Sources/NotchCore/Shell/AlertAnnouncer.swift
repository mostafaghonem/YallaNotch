import Foundation

/// What VoiceOver should say about the current alert: each alert once, however often it is shown.
public struct AlertAnnouncer: Equatable, Sendable {
    private var announced: UUID?

    public init() {}

    /// The text for `current` if it is new, else nil. It is asked after every change, such as the
    /// panel opening or closing over the alert.
    public mutating func announcement(for current: NotchAlert?) -> String? {
        guard let current, current.id != announced else { return nil }
        announced = current.id
        return [current.message, current.trailing].compactMap(\.self).joined(separator: ", ")
    }
}
