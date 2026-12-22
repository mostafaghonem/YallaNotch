import Foundation

/// Times as the timer writes them. All take whole seconds, already rounded up.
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

    /// Words, for VoiceOver.
    public static func spoken(_ seconds: Int, locale: Locale) -> String {
        Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(locale))
    }
}
