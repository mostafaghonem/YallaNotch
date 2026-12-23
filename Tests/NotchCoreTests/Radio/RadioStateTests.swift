import Foundation
import Testing

@testable import NotchCore

struct RadioStateTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private func time(_ seconds: TimeInterval) -> Date { start + seconds }

    /// A state that has been through `events`, all at `start`.
    private func state(_ events: RadioState.Event...) -> RadioState {
        var state = RadioState()
        for event in events { state.handle(event, at: start) }
        return state
    }

    /// Fails each attempt as it is opened, until none is left.
    private func exhaust(_ state: inout RadioState) -> [TimeInterval] {
        var waits: [TimeInterval] = []
        var now = start
        while let attempt = state.attempt {
            state.handle(.failed(attempt: attempt), at: now)
            guard let deadline = state.deadline else { break }
            waits.append(deadline.timeIntervalSince(now))
            now = deadline
            state.handle(.tick, at: now)
        }
        return waits
    }

    @Test func isOffAtFirst() {
        let state = RadioState()
        #expect(state.status == .off)
        #expect(!state.isOn)
        #expect(state.attempt == nil)
        #expect(state.deadline == nil)
        #expect(state.turnedOnAt == nil)
    }

    @Test func playOpensAnAttemptWithFifteenSeconds() {
        let state = state(.play)
        #expect(state.status == .connecting)
        #expect(state.attempt != nil)
        #expect(state.deadline == time(15))
        #expect(state.turnedOnAt == start)
    }

    @Test func startedMeansPlaying() {
        var state = state(.play)
        state.handle(.started(attempt: state.attempt ?? 0), at: time(2))
        #expect(state.status == .playing)
        #expect(state.deadline == nil)
    }

    @Test func playingAgainChangesNothing() {
        var state = state(.play)
        let before = state
        state.handle(.play, at: time(3))
        #expect(state == before)
    }

    @Test func connectingTooLongIsAFailure() {
        var state = state(.play)
        state.handle(.tick, at: time(14.9))
        #expect(state.status == .connecting)
        state.handle(.tick, at: time(15))
        #expect(state.status == .reconnecting(attempt: 1))
        #expect(state.attempt == nil)
        #expect(state.deadline == time(17))
    }

    @Test func triesAfterTheGivenDelaysAndThenGivesUp() {
        var state = state(.play)
        #expect(exhaust(&state) == [2, 5, 10, 20, 30])
        #expect(state.status == .unreachable)
        #expect(state.isOn)
        #expect(state.attempt == nil)
        #expect(state.deadline == nil)
    }

    @Test func givingUpWithoutANetworkSaysOffline() {
        var state = state(.play, .network(isUp: false))
        _ = exhaust(&state)
        #expect(state.status == .offline)
    }

    @Test func theReasonFollowsTheNetwork() {
        var state = state(.play)
        _ = exhaust(&state)
        state.handle(.network(isUp: false), at: time(100))
        #expect(state.status == .offline)
    }

    @Test func tryingAgainStartsAfresh() {
        var state = state(.play)
        _ = exhaust(&state)
        state.handle(.play, at: time(200))
        #expect(state.status == .connecting)
        #expect(state.deadline == time(215))
        #expect(exhaust(&state).count == 5)
    }

    @Test func aStallThatRecoversKeepsTheAttempt() {
        var state = state(.play)
        let attempt = state.attempt ?? 0
        state.handle(.started(attempt: attempt), at: time(1))
        state.handle(.stalled(attempt: attempt), at: time(5))
        #expect(state.status == .reconnecting(attempt: 0))
        #expect(state.deadline == time(20))
        state.handle(.stalled(attempt: attempt), at: time(9))
        #expect(state.deadline == time(20), "a repeated stall does not buy more time")
        state.handle(.started(attempt: attempt), at: time(10))
        #expect(state.status == .playing)
        #expect(state.attempt == attempt)
        #expect(state.deadline == nil)
    }

    @Test func aStallTooLongIsAFailure() {
        var state = state(.play)
        let attempt = state.attempt ?? 0
        state.handle(.started(attempt: attempt), at: time(1))
        state.handle(.stalled(attempt: attempt), at: time(5))
        state.handle(.tick, at: time(20))
        #expect(state.attempt == nil)
        #expect(state.deadline == time(22))
    }

    @Test func aStallWhileConnectingDoesNotExtendTheWait() {
        var state = state(.play)
        state.handle(.stalled(attempt: state.attempt ?? 0), at: time(10))
        #expect(state.deadline == time(15))
        #expect(state.status == .connecting)
    }

    @Test func aStreamThatStartsAndDiesStillRunsOutOfTries() {
        var state = state(.play)
        var now = start
        var failures = 0
        while let attempt = state.attempt, failures < 20 {
            state.handle(.started(attempt: attempt), at: now)
            state.handle(.failed(attempt: attempt), at: now + 1)
            failures += 1
            now = state.deadline ?? now
            state.handle(.tick, at: now)
        }
        #expect(failures == 6)
        #expect(state.status == .unreachable)
    }

    @Test func aHealthyRunForgetsEarlierFailures() {
        var state = state(.play)
        state.handle(.failed(attempt: state.attempt ?? 0), at: time(1))
        state.handle(.tick, at: time(3))
        state.handle(.failed(attempt: state.attempt ?? 0), at: time(4))
        state.handle(.tick, at: time(9))
        let attempt = state.attempt ?? 0
        state.handle(.started(attempt: attempt), at: time(10))
        state.handle(.failed(attempt: attempt), at: time(50))
        #expect(state.deadline == time(52))
        #expect(state.status == .reconnecting(attempt: 1))
    }

    @Test func eventsOfAnEarlierAttemptChangeNothing() {
        var state = state(.play)
        let old = state.attempt ?? 0
        state.handle(.stop, at: time(1))
        state.handle(.play, at: time(2))
        #expect(state.attempt != old, "numbers are not used again, not even after a stop")
        let before = state
        for event in [RadioState.Event.started(attempt: old), .stalled(attempt: old), .failed(attempt: old)] {
            state.handle(event, at: time(3))
            #expect(state == before)
        }
    }

    @Test func aRepeatedFailureCountsOnce() {
        var state = state(.play)
        let attempt = state.attempt ?? 0
        state.handle(.failed(attempt: attempt), at: time(1))
        let before = state
        state.handle(.failed(attempt: attempt), at: time(1))
        state.handle(.started(attempt: attempt), at: time(1))
        #expect(state == before)
    }

    @Test func aTickWithNothingDueChangesNothing() {
        var off = RadioState()
        off.handle(.tick, at: time(100))
        #expect(off == RadioState())
        var playing = state(.play)
        playing.handle(.started(attempt: playing.attempt ?? 0), at: time(1))
        let before = playing
        playing.handle(.tick, at: time(100))
        #expect(playing == before)
    }

    @Test(arguments: [RadioState.Event.stop, .slept, .otherAudioBegan])
    func stopAlwaysWins(_ event: RadioState.Event) {
        var connecting = state(.play)
        var playing = state(.play)
        playing.handle(.started(attempt: playing.attempt ?? 0), at: start)
        var waiting = state(.play)
        waiting.handle(.failed(attempt: waiting.attempt ?? 0), at: start)
        var failed = state(.play)
        _ = exhaust(&failed)
        var quiet = state(.play, .adhanBegan)
        connecting.handle(event, at: time(1))
        playing.handle(event, at: time(1))
        waiting.handle(event, at: time(1))
        failed.handle(event, at: time(100))
        quiet.handle(event, at: time(1))
        for var state in [connecting, playing, waiting, failed, quiet] {
            #expect(state.status == .off)
            #expect(state.attempt == nil)
            #expect(state.deadline == nil)
            #expect(state.turnedOnAt == nil)
            // Nothing that comes later starts it again.
            for later in [RadioState.Event.tick, .adhanEnded, .network(isUp: false), .network(isUp: true)] {
                state.handle(later, at: time(500))
                #expect(state.status == .off)
                #expect(state.attempt == nil)
            }
        }
    }

    @Test func theNetworkComingBackTriesAtOnce() {
        var waiting = state(.play, .network(isUp: false))
        waiting.handle(.failed(attempt: waiting.attempt ?? 0), at: time(1))
        waiting.handle(.network(isUp: true), at: time(1.5))
        #expect(waiting.status == .reconnecting(attempt: 1))
        #expect(waiting.attempt != nil)
        #expect(waiting.deadline == time(16.5))

        var failed = state(.play, .network(isUp: false))
        _ = exhaust(&failed)
        failed.handle(.network(isUp: true), at: time(100))
        #expect(failed.attempt != nil)
        #expect(exhaust(&failed).count == 5)
    }

    @Test func theNetworkComingBackReplacesAStalledAttempt() {
        var state = state(.play)
        let attempt = state.attempt ?? 0
        state.handle(.started(attempt: attempt), at: time(1))
        state.handle(.network(isUp: false), at: time(2))
        state.handle(.stalled(attempt: attempt), at: time(3))
        state.handle(.network(isUp: true), at: time(4))
        #expect(state.attempt != nil)
        #expect(state.attempt != attempt)
    }

    @Test func aNetworkThatWasNeverGoneTriesNothing() {
        var state = state(.play)
        state.handle(.failed(attempt: state.attempt ?? 0), at: time(1))
        let before = state
        state.handle(.network(isUp: true), at: time(2))
        #expect(state == before)
    }

    @Test func aNetworkChangeDoesNotTouchAPlayingStream() {
        var state = state(.play)
        state.handle(.started(attempt: state.attempt ?? 0), at: time(1))
        let attempt = state.attempt
        state.handle(.network(isUp: false), at: time(2))
        state.handle(.network(isUp: true), at: time(3))
        #expect(state.status == .playing)
        #expect(state.attempt == attempt)
    }

    @Test func theAdhanQuietsItAndItComesBackLive() {
        var state = state(.play)
        let attempt = state.attempt ?? 0
        state.handle(.started(attempt: attempt), at: time(1))
        state.handle(.adhanBegan, at: time(100))
        #expect(state.status == .adhan)
        #expect(state.isOn)
        #expect(state.attempt == nil)
        #expect(state.deadline == nil)
        state.handle(.failed(attempt: attempt), at: time(101))
        state.handle(.tick, at: time(200))
        #expect(state.status == .adhan)
        state.handle(.adhanEnded, at: time(300))
        #expect(state.status == .connecting)
        #expect(state.attempt != nil)
        #expect(state.attempt != attempt)
        #expect(state.deadline == time(315))
    }

    @Test func theAdhanQuietsAConnectionAndAWait() {
        let connecting = state(.play, .adhanBegan)
        var waiting = state(.play)
        waiting.handle(.failed(attempt: waiting.attempt ?? 0), at: start)
        waiting.handle(.adhanBegan, at: time(1))
        for var state in [connecting, waiting] {
            #expect(state.status == .adhan)
            #expect(state.deadline == nil)
            state.handle(.adhanEnded, at: time(60))
            #expect(state.status == .connecting)
            #expect(state.deadline == time(75))
        }
    }

    @Test func playDuringTheAdhanWaitsForItsEnd() {
        var state = state(.adhanBegan, .play)
        #expect(state.status == .adhan)
        #expect(state.attempt == nil)
        state.handle(.adhanEnded, at: time(30))
        #expect(state.status == .connecting)
    }

    @Test func stoppedDuringTheAdhanItStaysOff() {
        let state = state(.play, .adhanBegan, .stop, .adhanEnded)
        #expect(state.status == .off)
        #expect(state.attempt == nil)
    }

    @Test func repeatedAdhanEventsChangeNothing() {
        var state = state(.play, .adhanBegan)
        let quiet = state
        state.handle(.adhanBegan, at: time(5))
        #expect(state == quiet)
        state.handle(.adhanEnded, at: time(6))
        let back = state
        state.handle(.adhanEnded, at: time(7))
        #expect(state == back)
    }

    @Test func theAdhanLeavesAFailureAsItIs() {
        var state = state(.play)
        _ = exhaust(&state)
        state.handle(.adhanBegan, at: time(100))
        #expect(state.status == .unreachable)
        state.handle(.network(isUp: false), at: time(101))
        state.handle(.network(isUp: true), at: time(102))
        #expect(state.status == .adhan, "the network is back, but the adhan is still sounding")
        #expect(state.attempt == nil)
    }

    @Test func theTimeItWasTurnedOnStays() {
        var state = state(.play)
        state.handle(.failed(attempt: state.attempt ?? 0), at: time(1))
        state.handle(.tick, at: time(3))
        state.handle(.play, at: time(4))
        #expect(state.turnedOnAt == start)
    }
}
