import Foundation

/// What VoiceOver should say about the current alert: each alert once, however often it is shown.
public struct AlertAnnouncer: Equatable, Sendable {
    private var announced: UUID?

    public init() {}

    /// The text for `current` if it is new, else nil. A suspended queue resumes the same alert,
    /// so the last one is remembered while nothing shows.
    public mutating func announcement(for current: NotchAlert?) -> String? {
        guard let current, current.id != announced else { return nil }
        announced = current.id
        return [current.message, current.trailing].compactMap(\.self).joined(separator: ", ")
    }
}
