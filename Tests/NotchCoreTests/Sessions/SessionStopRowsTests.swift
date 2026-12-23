import Foundation
import NotchCore
import Testing

struct SessionStopRowsTests {
    private let now = Date(timeIntervalSince1970: 1_797_936_000)

    private func session(_ id: String, stop: SessionStop? = .process(pid: 500)) -> AgentSession {
        AgentSession(
            id: id, tool: .claude, title: id, folder: nil, state: .idle, step: nil, changedAt: now, pid: 500,
            stop: stop)
    }

    private func rows(_ sessions: AgentSession..., gone: Set<String> = []) -> [SessionRow] {
        sessions.map { SessionRow(session: $0, isGone: gone.contains($0.id)) }
    }

    @Test func oneClickOnlyAsksAndKeepGoesBack() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        #expect(state.question?.session.id == "a")
        #expect(state.notes.isEmpty)
        #expect(state.holdsList)
        state.keep()
        #expect(state.question == nil && !state.holdsList)
        #expect(state.confirm() == nil)
    }

    @Test func aSessionThatCannotBeStoppedGetsNoQuestion() {
        var state = SessionStopRows()
        state.ask(session("a", stop: nil), now: now)
        #expect(state.question == nil)
    }

    @Test func anotherRowMovesTheQuestion() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        state.ask(session("b"), now: now)
        #expect(state.confirm()?.id == "b")
        #expect(!state.isStopping("a"))
    }

    @Test func aSecondClickDoesNothing() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        #expect(state.confirm()?.id == "a")
        #expect(state.confirm() == nil)
        state.ask(session("a"), now: now)
        #expect(state.question == nil)
    }

    @Test func theQuestionClosesAfterHalfAMinute() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        #expect(state.deadline == now.addingTimeInterval(30))
        state.tick(now: now.addingTimeInterval(29))
        #expect(state.question != nil)
        state.tick(now: now.addingTimeInterval(30))
        #expect(state.question == nil && state.notes.isEmpty)
    }

    @Test(arguments: [true, false]) func aSessionThatEndsUnderTheQuestionClosesIt(stillListed: Bool) {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        let left = stillListed ? rows(session("a"), gone: ["a"]) : []
        state.update(rows: left, unreadable: [], now: now)
        #expect(state.question == nil)
        if stillListed {
            #expect(state.notes["a"] == .ended(since: now))
            #expect(state.holdsList)
            state.tick(now: now.addingTimeInterval(4))
        }
        #expect(state.notes.isEmpty && !state.holdsList)
    }

    @Test func aSessionThatChangesUnderTheQuestionClosesItAndSaysSo() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        state.update(rows: rows(session("a", stop: .process(pid: 501))), unreadable: [], now: now)
        #expect(state.question == nil)
        #expect(state.notes["a"] == .changed)
    }

    @Test func anUnchangedSessionKeepsItsQuestion() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        state.update(rows: rows(session("a")), unreadable: [], now: now)
        #expect(state.question != nil)
    }

    @Test func stoppingBecomesStillRunningTenSecondsAfterTheRequest() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        _ = state.confirm()
        #expect(state.deadline == nil)
        let asked = now.addingTimeInterval(3)
        state.finished("a", .requested, now: asked)
        state.tick(now: asked.addingTimeInterval(9))
        #expect(state.isStopping("a"))
        state.tick(now: asked.addingTimeInterval(10))
        #expect(state.notes["a"] == .stillRunning)
        state.ask(session("a"), now: now)
        #expect(state.question != nil && state.notes.isEmpty)
    }

    @Test(arguments: [true, false]) func stoppingEndsWhenTheSessionLeavesTheList(stillShown: Bool) {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        _ = state.confirm()
        state.finished("a", .requested, now: now)
        let left = stillShown ? rows(session("a"), gone: ["a"]) : []
        state.update(rows: left, unreadable: [], now: now)
        #expect(state.notes.isEmpty)
    }

    @Test func aListThatCannotBeReadDoesNotMeanItEnded() {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        _ = state.confirm()
        state.finished("a", .requested, now: now)
        state.update(rows: [], unreadable: [.claude], now: now)
        #expect(state.isStopping("a"))
    }

    @Test(arguments: [
        (SessionStopResult.failed, SessionStopRows.Note.failed), (.changed, .changed),
    ])
    func theRowSaysWhatWentWrong(result: SessionStopResult, note: SessionStopRows.Note) {
        var state = SessionStopRows()
        state.ask(session("a"), now: now)
        _ = state.confirm()
        state.finished("a", result, now: now)
        state.update(rows: rows(session("a")), unreadable: [], now: now)
        #expect(state.notes["a"] == note)
    }

    @Test func aResultForARowThatLeftIsDropped() {
        var state = SessionStopRows()
        state.finished("a", .failed, now: now)
        #expect(state.notes.isEmpty)
    }
}
