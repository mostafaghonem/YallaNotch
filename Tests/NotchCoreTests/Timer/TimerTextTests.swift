import Foundation
import Testing
@testable import NotchCore

struct TimerTextTests {
    private let english = Locale(identifier: "en_US")
    private let arabic = Locale(identifier: "ar_EG")

    @Test(arguments: [(1, "00:01"), (59, "00:59"), (60, "01:00"), (599, "09:59"), (600, "10:00")])
    func underAnHourAlwaysHasTwoDigitMinutes(_ seconds: Int, _ expected: String) {
        #expect(TimerText.clock(seconds, of: 1500, locale: english) == expected)
    }

    @Test func aTimerOfAnHourOrMoreKeepsTheHourAllTheWay() {
        #expect(TimerText.clock(3600, of: 3600, locale: english) == "1:00:00")
        #expect(TimerText.clock(3599, of: 3600, locale: english) == "0:59:59")
        #expect(TimerText.clock(59, of: 5400, locale: english) == "0:00:59")
    }

    @Test(arguments: [
        (59, "00:59", false), (60, "01:00", false), (3599, "59:59", false),
        (3600, "1:00", true), (3601, "1:01", true), (10800, "3:00", true),
    ])
    func compactSwitchesToHoursAndMinutesAtOneHourRoundingUp(_ seconds: Int, _ text: String, _ inHours: Bool) {
        let compact = TimerText.compact(seconds, locale: english)
        #expect(compact.text == text)
        #expect(compact.isHours == inHours)
    }

    @Test func digitsFollowTheLocale() {
        #expect(TimerText.clock(59, of: 60, locale: arabic) == "٠٠:٥٩")
    }

    @Test func spokenTimeIsWords() {
        #expect(TimerText.spoken(1472, locale: english) == "24 minutes, 32 seconds")
        #expect(TimerText.spoken(3600, locale: english) == "1 hour")
    }

    @Test(arguments: [(0.0, "00:00.00"), (0.3, "00:00.30"), (59.999, "00:59.99"), (754.56, "12:34.56"),
        (3600.0, "1:00:00.00"), (359_999.0, "99:59:59.00")])
    func theStopwatchShowsTheHundredthsGoneBy(_ elapsed: Double, _ expected: String) {
        #expect(TimerText.stopwatch(elapsed, locale: english) == expected)
    }

    @Test func stopwatchDigitsFollowTheLocale() {
        #expect(TimerText.stopwatch(61.25, locale: arabic).hasPrefix("٠١:٠١"))
        #expect(TimerText.stopwatch(61.25, locale: arabic).hasSuffix("٢٥"))
    }

    @Test(arguments: [(59, "00:59", false), (3599, "59:59", false), (3600, "1:00", true), (3659, "1:00", true),
        (3660, "1:01", true)])
    func compactElapsedCountsTheMinutesGoneBy(_ seconds: Int, _ text: String, _ inHours: Bool) {
        let compact = TimerText.compactElapsed(seconds, locale: english)
        #expect(compact.text == text)
        #expect(compact.isHours == inHours)
    }
}
