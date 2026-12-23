import Foundation

/// Times as the timer writes them. Those that take whole seconds take them already rounded.
public enum TimerText {
    private static let hour = 3600

    /// `mm:ss`, or `h:mm:ss` all the way through a session of an hour or more, so that the digits
    /// keep their places while it runs.
    public static func clock(_ seconds: Int, of length: Int, locale: Locale) -> String {
        let pattern: Duration.TimeFormatStyle.Pattern =
            max(seconds, length) >= hour ? .hourMinuteSecond : .minuteSecond(padMinuteToLength: 2)
        return Duration.seconds(seconds).formatted(.time(pattern: pattern).locale(locale))
    }

    /// For a narrow place: `mm:ss`, and from an hour `h:mm`, rounded up to the minute.
    public static func compact(_ seconds: Int, locale: Locale) -> (text: String, isHours: Bool) {
        guard seconds >= hour else { return (clock(seconds, of: seconds, locale: locale), false) }
        let minutes = (seconds + 59) / 60
        let text = Duration.seconds(minutes * 60).formatted(.time(pattern: .hourMinute).locale(locale))
        return (text, true)
    }

    /// The same for the stopwatch, which counts up: from an hour the minutes are those gone by.
    public static func compactElapsed(_ seconds: Int, locale: Locale) -> (text: String, isHours: Bool) {
        compact(seconds >= hour ? seconds / 60 * 60 : seconds, locale: locale)
    }

    /// `mm:ss.hh`, and `h:mm:ss.hh` from an hour, with the hundredths that have gone by.
    public static func stopwatch(_ elapsed: TimeInterval, locale: Locale) -> String {
        // A thousandth of a second above, so that date arithmetic does not show 0.29 for 0.30.
        let duration = Duration.milliseconds(Int64((max(0, elapsed) * 1000).rounded()))
        let pattern: Duration.TimeFormatStyle.Pattern =
            elapsed >= TimeInterval(hour)
            ? .hourMinuteSecond(padHourToLength: 1, fractionalSecondsLength: 2, roundFractionalSeconds: .down)
            : .minuteSecond(padMinuteToLength: 2, fractionalSecondsLength: 2, roundFractionalSeconds: .down)
        return duration.formatted(.time(pattern: pattern).locale(locale))
    }

    /// Words, for VoiceOver.
    public static func spoken(_ seconds: Int, locale: Locale) -> String {
        Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(locale))
    }
}
