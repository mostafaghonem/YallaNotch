import Foundation
import NotchCore
import Testing

private let start = Date(timeIntervalSince1970: 1_000_000)

struct MusicPillTests {
    @Test func activeWhilePlayingAndTenSecondsAfterPausing() {
        var pill = MusicPill()
        pill.update(isPlaying: true, source: "a", now: start)
        #expect(pill.activatedAt == start)
        #expect(pill.deadline == nil)
        pill.update(isPlaying: false, source: "a", now: start + 5)
        #expect(pill.activatedAt == start)
        #expect(pill.deadline == start + 15)
        pill.update(isPlaying: false, source: "a", now: start + 14)
        #expect(pill.activatedAt == start)
        pill.update(isPlaying: false, source: "a", now: start + 15)
        #expect(pill.activatedAt == nil)
        #expect(pill.deadline == nil)
    }

    @Test func resumingInTimeKeepsIt() {
        var pill = MusicPill()
        pill.update(isPlaying: true, source: "a", now: start)
        pill.update(isPlaying: false, source: "a", now: start + 5)
        pill.update(isPlaying: true, source: "a", now: start + 6)
        #expect(pill.activatedAt == start)
        #expect(pill.deadline == nil)
    }

    @Test func somethingFoundPausedIsNotActive() {
        var pill = MusicPill()
        pill.update(isPlaying: false, source: "a", now: start)
        #expect(pill.activatedAt == nil)
    }

    @Test func aPausedSessionTakingOverIsNotAPause() {
        var pill = MusicPill()
        pill.update(isPlaying: true, source: "a", now: start)
        pill.update(isPlaying: false, source: "b", now: start + 1)
        #expect(pill.activatedAt == nil)
    }

    @Test func nothingPlayingEndsItAtOnce() {
        var pill = MusicPill()
        pill.update(isPlaying: true, source: "a", now: start)
        pill.clear()
        #expect(pill.activatedAt == nil)
    }
}
