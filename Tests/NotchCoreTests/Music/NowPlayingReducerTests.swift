import Foundation
import NotchCore
import Testing

private let start = Date(timeIntervalSince1970: 1_000_000)

private func line(diff: Bool, _ payload: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["type": "data", "diff": diff, "payload": payload])
}

private func track(_ title: String = "Song", _ extra: [String: Any] = [:]) -> [String: Any] {
    var payload: [String: Any] = [
        "title": title, "artist": "Artist", "album": "Album", "durationMicros": 240_000_000,
        "elapsedTimeMicros": 10_000_000, "timestampEpochMicros": 1_000_000_000_000, "playing": true,
        "playbackRate": 1, "bundleIdentifier": "test.player",
    ]
    payload.merge(extra) { _, new in new }
    return payload
}

private func reduced(_ lines: [Data], now: Date = start) -> NowPlayingState? {
    var reducer = NowPlayingReducer()
    for each in lines { reducer.apply(each, now: now) }
    return reducer.state
}

struct NowPlayingReducerTests {
    @Test func aFullLineGivesTheWholeState() throws {
        let state = try #require(reduced([line(diff: false, track())]))
        #expect(state.title == "Song")
        #expect(state.artist == "Artist")
        #expect(state.album == "Album")
        #expect(state.duration == 240)
        #expect(state.elapsed(at: start) == 10)
        #expect(state.isPlaying)
        #expect(state.bundleIdentifier == "test.player")
        #expect(state.artwork == nil)
    }

    @Test func aDiffChangesOnlyWhatItNames() throws {
        let state = try #require(reduced([
            line(diff: false, track()),
            line(diff: true, ["playing": false, "playbackRate": 0, "elapsedTimeMicros": 12_000_000]),
        ]))
        #expect(state.title == "Song")
        #expect(!state.isPlaying)
        #expect(state.elapsed(at: start + 60) == 12)
    }

    @Test func nullRemovesAKey() throws {
        let state = try #require(reduced([
            line(diff: false, track()),
            line(diff: true, ["artist": NSNull(), "durationMicros": NSNull()]),
        ]))
        #expect(state.artist == "")
        #expect(state.duration == nil)
    }

    @Test func anEmptyPayloadOrNoTitleIsNothingPlaying() throws {
        #expect(try reduced([line(diff: false, track()), line(diff: false, [:])]) == nil)
        #expect(try reduced([line(diff: false, track()), line(diff: true, ["title": NSNull()])]) == nil)
    }

    @Test func malformedLinesAreIgnored() throws {
        var reducer = NowPlayingReducer()
        reducer.apply(try line(diff: false, track()), now: start)
        let before = reducer.state
        for text in ["", "nonsense", "{\"type\":\"data\"", "[1,2]", "{\"type\":\"other\",\"payload\":{}}",
            "{\"type\":\"data\",\"diff\":false}"]
        {
            let applied = reducer.apply(Data(text.utf8), now: start)
            #expect(!applied)
        }
        #expect(reducer.state == before)
    }

    @Test func arabicTextIsKeptExactly() throws {
        let title = "أغنية الاختبار الأولى - مرحبا"
        #expect(try reduced([line(diff: false, track(title))])?.title == title)
    }

    @Test func theParentApplicationStandsForItsHelpers() throws {
        let payload = track("Song", ["parentApplicationBundleIdentifier": "test.browser"])
        #expect(try reduced([line(diff: false, payload)])?.bundleIdentifier == "test.browser")
    }

    @Test func elapsedMovesOnWhilePlayingAndStaysWithinTheTrack() throws {
        let state = try #require(reduced([line(diff: false, track())]))
        #expect(state.elapsed(at: start + 5) == 15)
        #expect(state.elapsed(at: start + 1000) == 240)
        #expect(state.elapsed(at: start - 1000) == 0)
    }

    @Test func elapsedFollowsTheRate() throws {
        let state = try #require(reduced([line(diff: false, track("Song", ["playbackRate": 2]))]))
        #expect(state.elapsed(at: start + 5) == 20)
    }

    @Test(arguments: [0, nil] as [Int?])
    func aZeroOrMissingDurationIsUnknown(duration: Int?) throws {
        var payload = track()
        payload["durationMicros"] = duration
        let state = try #require(reduced([line(diff: false, payload)]))
        #expect(state.duration == nil)
        #expect(state.elapsed(at: start + 1000) == 1010)
        #expect(!state.canSeek)
    }

    @Test func pausingWithoutNewTimingKeepsThePosition() throws {
        var reducer = NowPlayingReducer()
        reducer.apply(try line(diff: false, track()), now: start)
        reducer.apply(try line(diff: true, ["playing": false]), now: start + 30)
        #expect(reducer.state?.elapsed(at: start + 500) == 40)
    }

    @Test func resumingWithoutNewTimingDoesNotCountThePause() throws {
        var reducer = NowPlayingReducer()
        let paused = track("Song", ["playing": false, "playbackRate": 0])
        reducer.apply(try line(diff: false, paused), now: start)
        reducer.apply(try line(diff: true, ["playing": true]), now: start + 100)
        #expect(reducer.state?.elapsed(at: start + 100) == 10)
        #expect(reducer.state?.elapsed(at: start + 103) == 13)
    }

    @Test func aNewTrackClearsTheOldArtwork() throws {
        let art = Data([1, 2, 3]).base64EncodedString()
        for diff in [true, false] {
            let next: [String: Any] = diff ? ["title": "Next"] : track("Next")
            let state = try #require(reduced([
                line(diff: false, track("Song", ["artworkData": art])), line(diff: diff, next),
            ]))
            #expect(state.title == "Next")
            #expect(state.artwork == nil)
            #expect(state.isAwaitingArtwork(at: start + 0.5))
            #expect(!state.isAwaitingArtwork(at: start + 1))
        }
    }

    @Test func artworkThatArrivesLateIsTaken() throws {
        let art = Data([1, 2, 3])
        let state = try #require(reduced([
            line(diff: false, track()), line(diff: true, ["artworkData": art.base64EncodedString()]),
        ]))
        #expect(state.artwork(at: start + 100) == art)
        #expect(!state.isAwaitingArtwork(at: start))
    }

    @Test func aFullLineForTheSameTrackKeepsItsArtworkThroughTheGrace() throws {
        let art = Data([1, 2, 3])
        let state = try #require(reduced([
            line(diff: false, track("Song", ["artworkData": art.base64EncodedString()])),
            line(diff: false, track()),
        ]))
        #expect(state.artwork(at: start + 0.5) == art)
        #expect(state.artwork(at: start + 1) == nil)
        #expect(state.artworkDeadline == start + 1)
    }

    @Test func commandsAreAllowedWhenNothingSaysOtherwise() throws {
        let state = try #require(reduced([line(diff: false, track())]))
        #expect(state.canSkipForward && state.canSkipBack && state.canSeek)
    }

    @Test func commandsFollowWhatThePlayerSupports() throws {
        let commands: [[String: Any]] = [
            ["id": 4, "enabled": true], ["id": 5, "enabled": false], ["id": 2, "enabled": true],
        ]
        let state = try #require(reduced([line(diff: false, track("Song", ["supportedCommands": commands]))]))
        #expect(state.canSkipForward)
        #expect(!state.canSkipBack)
        #expect(!state.canSeek)
        let empty = try #require(reduced([line(diff: false, track("Song", ["supportedCommands": [Any]()]))]))
        #expect(!empty.canSkipForward && !empty.canSkipBack && !empty.canSeek)
    }

    @Test func seekingNeedsItsCommand() throws {
        let commands: [[String: Any]] = [["id": 24, "enabled": true]]
        let state = try #require(reduced([line(diff: false, track("Song", ["supportedCommands": commands]))]))
        #expect(state.canSeek)
    }
}
