import Foundation

public enum AlertKind: String, CaseIterable, Codable, Sendable {
    case charging, lowBattery, timerFinished
}

public enum AlertTint: String, Sendable {
    case neutral, positive, warning, critical
}

public struct NotchAlert: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let kind: AlertKind
    public let symbol: String
    public let message: String
    public let trailing: String?
    public let tint: AlertTint
    public let createdAt: Date

    public init(
        id: UUID = UUID(), kind: AlertKind, symbol: String, message: String,
        trailing: String?, tint: AlertTint, createdAt: Date
    ) {
        self.id = id
        self.kind = kind
        self.symbol = symbol
        self.message = message
        self.trailing = trailing
        self.tint = tint
        self.createdAt = createdAt
    }
}

/// Shows one alert at a time, at most one per kind. The caller schedules `deadlineReached` for `deadline`.
public struct AlertQueue: Equatable, Sendable {
    public private(set) var current: NotchAlert?
    public private(set) var deadline: Date?
    private var waiting: [NotchAlert] = []
    private var isSuspended = false

    public init() {}

    public mutating func enqueue(_ a: NotchAlert, now: Date) {
        if current?.kind == a.kind {
            show(a, now: now)
            return
        }
        if let index = waiting.firstIndex(where: { $0.kind == a.kind }) {
            waiting[index] = a
        } else {
            waiting.append(a)
        }
        advance(now: now)
    }

    public mutating func setSuspended(_ s: Bool, now: Date) {
        guard s != isSuspended else { return }
        isSuspended = s
        guard s else {
            advance(now: now)
            return
        }
        if let current {
            waiting.insert(current, at: 0)
            self.current = nil
            deadline = nil
        }
    }

    public mutating func deadlineReached(now: Date) {
        guard let deadline, now >= deadline else { return }
        current = nil
        self.deadline = nil
        advance(now: now)
    }

    private mutating func show(_ alert: NotchAlert, now: Date) {
        current = alert
        deadline = now.addingTimeInterval(3)
    }

    /// Shows the next waiting alert that is not stale, if nothing is showing.
    private mutating func advance(now: Date) {
        guard !isSuspended, current == nil else { return }
        while !waiting.isEmpty {
            let next = waiting.removeFirst()
            if now.timeIntervalSince(next.createdAt) <= 10 {
                show(next, now: now)
                return
            }
        }
    }
}
