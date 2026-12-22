import Foundation

/// The timer between launches, under one key.
public struct TimerStore {
    public static let key = "timer.state"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func save(_ engine: TimerEngine) {
        // Encoding fails only for a number that is not finite, which no engine holds.
        guard let data = try? JSONEncoder().encode(engine) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// The saved timer, or a fresh one. A finish that happened while the app was closed is kept as
    /// `lastFinish`, and its event is dropped, so that nothing alerts at launch.
    public func restore(now: Date) -> TimerEngine {
        guard let data = defaults.data(forKey: Self.key),
            let saved = try? JSONDecoder().decode(TimerEngine.self, from: data), saved.isValid
        else { return TimerEngine() }
        var engine = saved
        _ = engine.tick(now: now)
        if engine != saved { save(engine) }
        return engine
    }
}
