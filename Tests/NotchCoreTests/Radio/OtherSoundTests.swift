import Foundation
import Testing

@testable import NotchCore

struct OtherSoundTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private func time(_ seconds: TimeInterval) -> Date { start + seconds }

    @Test func nothingPlayingIsNotPaused() {
        var sound = OtherSound()
        let unknown = sound.radioStarted(at: start)
        _ = sound.report(isPlaying: false, source: "a", at: start)
        let stopped = sound.radioStarted(at: start)
        #expect(!unknown)
        #expect(!stopped)
    }

    @Test func whatPlaysIsPaused() {
        var sound = OtherSound()
        _ = sound.report(isPlaying: true, source: "a", at: start)
        let pauses = sound.radioStarted(at: time(1))
        #expect(pauses)
    }

    @Test func startingToPlayIsNoticed() {
        var sound = OtherSound()
        let first = sound.report(isPlaying: true, source: "a", at: start)
        let still = sound.report(isPlaying: true, source: "a", at: time(1))
        let stopped = sound.report(isPlaying: false, source: "a", at: time(2))
        let again = sound.report(isPlaying: true, source: "a", at: time(3))
        #expect([first, still, stopped, again] == [true, false, false, true])
    }

    @Test func reportsFromBeforeThePauseTakesAreNotAStart() {
        var sound = OtherSound()
        _ = sound.report(isPlaying: true, source: "a", at: start)
        _ = sound.radioStarted(at: time(10))
        let still = sound.report(isPlaying: true, source: "a", at: time(10.1))
        let paused = sound.report(isPlaying: false, source: "a", at: time(10.5))
        #expect(!still)
        #expect(!paused)
    }

    @Test func aLateReportAfterThePauseIsNotAStart() {
        var sound = OtherSound()
        _ = sound.report(isPlaying: true, source: "a", at: start)
        _ = sound.radioStarted(at: time(10))
        _ = sound.report(isPlaying: false, source: "a", at: time(10.3))
        let late = sound.report(isPlaying: true, source: "a", at: time(10.6))
        _ = sound.report(isPlaying: false, source: "a", at: time(10.9))
        let resumed = sound.report(isPlaying: true, source: "a", at: time(14))
        #expect(!late)
        #expect(resumed)
    }

    @Test func anotherAppStartingRightAfterThePauseCounts() {
        var sound = OtherSound()
        _ = sound.report(isPlaying: true, source: "a", at: start)
        _ = sound.radioStarted(at: time(10))
        _ = sound.report(isPlaying: false, source: "a", at: time(10.2))
        let other = sound.report(isPlaying: true, source: "b", at: time(11))
        #expect(other)
    }

    @Test func withoutAPauseThereIsNoGrace() {
        var sound = OtherSound()
        _ = sound.radioStarted(at: start)
        let begun = sound.report(isPlaying: true, source: "a", at: time(0.5))
        #expect(begun)
    }

    @Test func aPlayerThatIgnoresThePauseDoesNotStopTheRadio() {
        var sound = OtherSound()
        _ = sound.report(isPlaying: true, source: "a", at: start)
        _ = sound.radioStarted(at: time(1))
        let later = sound.report(isPlaying: true, source: "a", at: time(60))
        #expect(!later)
    }

    @Test(arguments: [
        ("com.example.app", "com.example.app", true),
        ("com.example.app.dev", "com.example.app", true),
        ("com.example.app", "com.example.app.dev", true),
        ("com.example.app.dev", "com.example.app.dev", true),
        ("com.example.other", "com.example.app", false),
        ("com.example.app.helper", "com.example.app", false),
    ])
    func knowsItsOwnReports(_ reported: String, _ own: String, _ expected: Bool) {
        #expect(OtherSound.isOwn(reported, own: own) == expected)
    }

    @Test func withoutIdentifiersNothingIsOurs() {
        #expect(!OtherSound.isOwn(nil, own: "com.example.app"))
        #expect(!OtherSound.isOwn("com.example.app", own: nil))
    }
}
