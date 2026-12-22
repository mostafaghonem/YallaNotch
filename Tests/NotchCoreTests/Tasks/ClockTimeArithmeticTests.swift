import Foundation
import Testing
@testable import NotchCore

struct ClockTimeArithmeticTests {
    @Test func addingMinutesGoesRoundTheClock() {
        #expect(taskClock(23, 30).adding(minutes: 60) == taskClock(0, 30))
        #expect(taskClock(0, 15).adding(minutes: -30) == taskClock(23, 45))
        #expect(taskClock(9, 45).adding(minutes: 15) == taskClock(10, 0))
        #expect(taskClock(9, 45).adding(minutes: 48 * 60) == taskClock(9, 45))
    }

    @Test(arguments: [(0, 0), (2, 30), (12, 0), (23, 59)])
    func keepsItsValueThroughAPickerDate(time: (Int, Int)) {
        let clock = taskClock(time.0, time.1)
        #expect(ClockTime(pickerDate: clock.pickerDate) == clock)
    }

    /// Nothing of the machine's zone or clock changes is in it.
    @Test func thePickerDateIsOnAFixedDayInGMT() {
        #expect(taskClock(2, 30).pickerDate == Date(timeIntervalSinceReferenceDate: 9000))
    }
}
