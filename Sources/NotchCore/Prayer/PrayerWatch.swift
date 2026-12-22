import Foundation

/// Decides which prayer to announce. Ask it at launch, at every prayer, after sleep and after any
/// change of clock or choice; it announces a prayer once, as its time passes between two looks.
public struct PrayerWatch: Sendable {
    /// A prayer that began longer ago than this is no longer announced.
    public static let longestDelay: TimeInterval = 600
    /// The same prayer this close to one already announced is the same prayer, moved by a change of
    /// city, method or Asr rule. Hanafi Asr comes well over an hour after the standard one at most.
    static let sameOccurrence: TimeInterval = 2 * 3600

    private var calculator: PrayerCalculator?
    private var lastLooked: Date?
    private var announced: [Prayer: Date] = [:]

    public init() {}

    /// The prayer whose time has come since the last look, if any.
    ///
    /// The first look announces nothing. A changed calculator announces only what the old one had
    /// due, and what the new one puts in the past is never news.
    public mutating func due(_ new: PrayerCalculator, at now: Date) -> PrayerMoment? {
        let old = calculator
        calculator = new
        let since = lastLooked
        // What was announced more than a moment ahead of a clock that has gone back was announced
        // by a clock that was wrong, and is still to come.
        if let since, now < since {
            announced = announced.filter { $0.value <= now.addingTimeInterval(Self.longestDelay) }
        }
        // Also when the clock went back, so that a clock that was ahead does not silence the watch.
        lastLooked = now
        guard let old, let since, let moment = old.latest(at: now),
            moment.date > since, now.timeIntervalSince(moment.date) <= Self.longestDelay
        else { return nil }
        if let earlier = announced[moment.prayer],
            abs(moment.date.timeIntervalSince(earlier)) < Self.sameOccurrence {
            return nil
        }
        announced[moment.prayer] = moment.date
        return moment
    }
}
