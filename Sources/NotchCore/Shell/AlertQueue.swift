import Foundation

public enum AlertKind: String, CaseIterable, Codable, Sendable {
    case charging, lowBattery, timerFinished, taskStarted, prayerTime, airDropSent, linkCleaned, aiMessage

    /// How long it shows.
    public var duration: TimeInterval {
        switch self {
        case .lowBattery, .timerFinished, .airDropSent: 3
        // Charging: as long as its text may still change from "Plugged in".
        case .charging, .linkCleaned, .aiMessage: 5
        case .taskStarted: 8
        case .prayerTime: 10
        }
    }

    /// How long after `createdAt` it may still come on.
    public var longestWait: TimeInterval {
        switch self {
        case .charging, .lowBattery, .timerFinished, .airDropSent, .aiMessage: 10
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
    /// Opening the surface while this alert shows selects this tab, and so does a click on the
    /// alert in the open surface when no module deals with it.
    public let tab: ModuleID?
    /// A module does something when this alert is clicked, so hovering must not open the surface
    /// while it shows: the pointer on its way to click would move on to a panel.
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
/// An alert waits only behind another alert. The caller schedules `deadlineReached` for `deadline`.
/// An alert that has waited too long is dropped, never shown late.
public struct AlertQueue: Equatable, Sendable {
    public private(set) var current: NotchAlert?
    public private(set) var deadline: Date?
    private var waiting: [NotchAlert] = []
    /// The kinds of the alerts dropped as stale since `takeStale`, for the log.
    private var stale: [AlertKind] = []

    public init() {}

    public mutating func enqueue(_ a: NotchAlert, now: Date) {
        guard !isStale(a, at: now) else {
            stale.append(a.kind)
            return
        }
        // Each task is news of its own; of any other kind only the latest is.
        if a.kind != .taskStarted {
            if current?.kind == a.kind {
                show(a, now: now)
                return
            }
            if let index = waiting.firstIndex(where: { $0.kind == a.kind }) {
                waiting[index] = a
                advance(now: now)
                return
            }
        }
        waiting.append(a)
        advance(now: now)
    }

    /// Changes the alert with `a`'s id, showing or waiting, and leaves its time as it was. Nothing
    /// happens if it has gone: a change is not news of its own.
    public mutating func update(_ a: NotchAlert) {
        if current?.id == a.id {
            current = a
        } else if let index = waiting.firstIndex(where: { $0.id == a.id }) {
            waiting[index] = a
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

    /// Forgets the alert `id`, as when its news is no longer true: waiting or on screen.
    public mutating func withdraw(_ id: NotchAlert.ID, now: Date) {
        waiting.removeAll { $0.id == id }
        dismiss(id, now: now)
    }

    /// Forgets every alert of `kinds`, as when its switch is turned off: waiting or on screen.
    /// Returns the kinds of the alerts it removed, one for each.
    @discardableResult
    public mutating func drop(_ kinds: Set<AlertKind>, now: Date) -> [AlertKind] {
        let shown = current.flatMap { kinds.contains($0.kind) ? $0.kind : nil }
        let removed = [shown].compactMap(\.self) + waiting.map(\.kind).filter(kinds.contains)
        waiting.removeAll { kinds.contains($0.kind) }
        if shown != nil { clear(now: now) }
        return removed
    }

    /// The kinds of the alerts dropped as stale since the last call, one for each.
    public mutating func takeStale() -> [AlertKind] {
        defer { stale = [] }
        return stale
    }

    private func isStale(_ alert: NotchAlert, at now: Date) -> Bool {
        now.timeIntervalSince(alert.createdAt) > alert.kind.longestWait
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
        guard current == nil else { return }
        while !waiting.isEmpty {
            let next = waiting.removeFirst()
            guard !isStale(next, at: now) else {
                stale.append(next.kind)
                continue
            }
            show(next, now: now)
            return
        }
    }
}
