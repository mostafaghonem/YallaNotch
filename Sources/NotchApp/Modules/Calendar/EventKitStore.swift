import EventKit
import NotchCore

/// The user's calendars. `EKEvent` objects stay in here, and fetching them, which blocks, happens
/// on this actor's executor and not on the main thread.
actor EventKitStore: CalendarStore {
    /// Made at the first request or fetch, so that nothing exists before access is wanted.
    private var store: EKEventStore?

    nonisolated var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notAsked
        case .fullAccess: .granted
        case .denied, .restricted, .writeOnly: .denied
        @unknown default: .denied
        }
    }

    func requestAccess() async {
        let asking = eventStore()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            // EventKit calls this off the main thread. The answer is read from `access`.
            asking.requestFullAccessToEvents { @Sendable _, _ in continuation.resume() }
        }
        // A store made before the answer may go on seeing nothing: the next fetch makes another.
        store = nil
    }

    func events(in window: DateInterval) async -> [CalendarEvent] {
        // Fetches queue here: one that has been replaced must not run.
        guard !Task.isCancelled, access == .granted else { return [] }
        let store = eventStore()
        let predicate = store.predicateForEvents(withStart: window.start, end: window.end, calendars: nil)
        return store.events(matching: predicate).compactMap(Self.event)
    }

    nonisolated func changes() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged).map({ _ in () }) {
                    continuation.yield()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func eventStore() -> EKEventStore {
        if let store { return store }
        let made = EKEventStore()
        store = made
        return made
    }

    /// Nil for a cancelled event, and for one without its dates.
    private static func event(_ event: EKEvent) -> CalendarEvent? {
        guard event.status != .canceled, let start = event.startDate, let end = event.endDate else { return nil }
        // Attendees are read for the user's own answer and nothing else.
        let isDeclined = event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
        // Repeats of one event share its identifier.
        let identifier = event.eventIdentifier ?? event.calendarItemIdentifier
        return CalendarEvent(
            id: "\(identifier)@\(start.timeIntervalSinceReferenceDate)", title: event.title ?? "", start: start,
            end: end, isAllDay: event.isAllDay, isDeclined: isDeclined, colour: colour(of: event.calendar))
    }

    /// A middle grey when the calendar has no colour to give.
    private static func colour(of calendar: EKCalendar?) -> CalendarColour {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let converted = calendar?.cgColor?.converted(to: space, intent: .defaultIntent, options: nil),
            let parts = converted.components, parts.count >= 3
        else { return CalendarColour(red: 0.5, green: 0.5, blue: 0.5) }
        return CalendarColour(red: parts[0], green: parts[1], blue: parts[2])
    }
}
