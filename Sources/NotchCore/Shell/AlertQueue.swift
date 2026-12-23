import Foundation

public enum AlertKind: String, CaseIterable, Codable, Sendable {
    case charging, lowBattery, timerFinished, taskStarted, prayerTime, airDropSent, linkCleaned

    /// How long it shows.
    public var duration: TimeInterval {
        switch self {
        case .lowBattery, .timerFinished, .airDropSent: 3
        // Charging: as long as its text may still change from "Plugged in".
        case .charging, .linkCleaned: 5
        case .taskStarted: 8
        case .prayerTime: 10
        }
    }

    /// How long after `createdAt` it may still come on.
    public var longestWait: TimeInterval {
        switch self {
        case .charging, .lowBattery, .timerFinished, .airDropSent: 10
        // A late offer to undo is worse than none.
        case .linkCleaned: 5
        case .taskStarted: 120
        case .prayerTime: 600
        }
    }
}

public enum AlertTint: String, Sendable {
    case neutral, positive, warning, critical, pink
}

public struct NotchAlert: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let kind: AlertKind
    public let symbol: String
    public let message: String
    public let trailing: String?
    /// The colour of the symbol.
    public let tint: AlertTint
    /// The colour of `trailing`. Nil for the quiet one of a time or a count.
    public let trailingTint: AlertTint?
    /// A check mark follows `trailing`: what the alert reports is done.
    public let marksDone: Bool
    public let createdAt: Date
    /// Opening the surface while this alert shows selects this tab.
    public let tab: ModuleID?
    /// A module does something when this alert is clicked, so hovering must not open the surface
    /// while it shows, or the click could never be made.
    public let handlesClick: Bool
    /// `trailing` names what a click does, and is drawn as an action rather than a value.
    public let trailingIsAction: Bool

    public init(
        id: UUID = UUID(), kind: AlertKind, symbol: String, message: String,
        trailing: String?, tint: AlertTint, createdAt: Date, tab: ModuleID? = nil, handlesClick: Bool = false,
        trailingIsAction: Bool = false, trailingTint: AlertTint? = nil, marksDone: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.symbol = symbol
        self.message = message
        self.trailing = trailing
        self.tint = tint
        self.createdAt = createdAt
        self.tab = tab
        self.handlesClick = handlesClick
        self.trailingIsAction = trailingIsAction
        self.trailingTint = trailingTint
        self.marksDone = marksDone
    }
}

/// Shows one alert at a time. One waits per kind, except that started tasks queue up in order.
/// The caller schedules `deadlineReached` for `deadline`. An alert that has waited too long is
/// dropped, never shown late.
public struct AlertQueue: Equatable, Sendable {
    private struct Waiting: Equatable, Sendable {
        let alert: NotchAlert
        /// It was on screen when the panel opened, so it returns only if it is still news.
        var wasShown = false

        func isStale(at now: Date) -> Bool {
            now.timeIntervalSince(alert.createdAt) > (wasShown ? 10 : alert.kind.longestWait)
        }
    }

    public private(set) var current: NotchAlert?
    public private(set) var deadline: Date?
    private var waiting: [Waiting] = []
    private var isSuspended = false

    public init() {}

    public mutating func enqueue(_ a: NotchAlert, now: Date) {
        guard !Waiting(alert: a).isStale(at: now) else { return }
        // Each task is news of its own; of any other kind only the latest is.
        if a.kind != .taskStarted {
            if current?.kind == a.kind {
                show(a, now: now)
                return
            }
            if let index = waiting.firstIndex(where: { $0.alert.kind == a.kind }) {
                waiting[index] = Waiting(alert: a)
                advance(now: now)
                return
            }
        }
        waiting.append(Waiting(alert: a))
        advance(now: now)
    }

    /// Changes the alert with `a`'s id, showing or waiting, and leaves its time as it was. Nothing
    /// happens if it has gone: a change is not news of its own.
    public mutating func update(_ a: NotchAlert) {
        if current?.id == a.id {
            current = a
        } else if let index = waiting.firstIndex(where: { $0.alert.id == a.id }) {
            waiting[index] = Waiting(alert: a, wasShown: waiting[index].wasShown)
        }
    }

    public mutating func setSuspended(_ s: Bool, now: Date) {
        guard s != isSuspended else { return }
        isSuspended = s
        guard s else {
            advance(now: now)
            return
        }
        if let current {
            waiting.insert(Waiting(alert: current, wasShown: true), at: 0)
            self.current = nil
            deadline = nil
        }
    }

    public mutating func deadlineReached(now: Date) {
        guard let deadline, now >= deadline else { return }
        clear(now: now)
    }

    /// Takes `id` off the screen before its time. Nothing happens if something else is on it.
    public mutating func dismiss(_ id: NotchAlert.ID, now: Date) {
        guard current?.id == id else { return }
        clear(now: now)
    }

    /// Forgets the alert `id`, as when its news is no longer true: waiting, set aside by the open
    /// panel, or on screen.
    public mutating func withdraw(_ id: NotchAlert.ID, now: Date) {
        waiting.removeAll { $0.alert.id == id }
        dismiss(id, now: now)
    }

    /// Forgets every alert of `kinds`, as when its switch is turned off: waiting, set aside by the
    /// open panel, or on screen.
    public mutating func drop(_ kinds: Set<AlertKind>, now: Date) {
        waiting.removeAll { kinds.contains($0.alert.kind) }
        if let current, kinds.contains(current.kind) { clear(now: now) }
    }

    private mutating func clear(now: Date) {
        current = nil
        deadline = nil
        advance(now: now)
    }

    private mutating func show(_ alert: NotchAlert, now: Date) {
        current = alert
        deadline = now.addingTimeInterval(alert.kind.duration)
    }

    /// Shows the next waiting alert that is not stale, if nothing is showing.
    private mutating func advance(now: Date) {
        guard !isSuspended, current == nil else { return }
        while !waiting.isEmpty {
            let next = waiting.removeFirst()
            if !next.isStale(at: now) {
                show(next.alert, now: now)
                return
            }
        }
    }
}
