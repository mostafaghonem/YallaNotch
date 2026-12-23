import Foundation
import NotchCore
import Testing

struct SessionBoardTests {
    private let now = Date(timeIntervalSince1970: 1_797_936_000)

    private func session(_ id: String, pid: Int32 = 500, state: SessionState = .idle) -> AgentSession {
        AgentSession(
            id: id, tool: .claude, title: id, folder: nil, state: state, step: nil, changedAt: now, pid: pid,
            stop: .process(pid: pid))
    }

    private func scan(_ sessions: AgentSession..., unreadable: [AgentTool] = []) -> SessionScan {
        SessionScan(sessions: sessions, unreadable: unreadable)
    }

    private func board(_ sessions: AgentSession...) -> SessionBoard {
        var board = SessionBoard()
        board.show(SessionScan(sessions: sessions, unreadable: []), now: now)
        return board
    }

    @Test func nothingIsKnownBeforeTheFirstAnswer() {
        #expect(!SessionBoard().isLoaded)
        #expect(board().isLoaded)
    }

    /// The pointer is elsewhere: the question alone holds the list, so the ended row can say so.
    @Test func aRowThatEndsUnderItsQuestionStaysToSaySoAndThenLeaves() {
        var board = board(session("a"), session("b"))
        board.ask("a", now: now)
        board.show(scan(session("b")), now: now)
        #expect(board.rows.map(\.id) == ["a", "b"])
        #expect(board.rows.first?.isGone == true)
        #expect(board.stops.question == nil)
        #expect(board.stops.notes["a"] == .ended(since: now))
        board.show(scan(session("b")), now: now.addingTimeInterval(2))
        #expect(board.rows.map(\.id) == ["a", "b"])
        board.tick(now: now.addingTimeInterval(4))
        #expect(board.rows.map(\.id) == ["b"])
        #expect(board.stops.notes.isEmpty)
    }

    @Test func theListStandsStillUnderAQuestionAndMovesOnOnceItIsAnswered() {
        var board = board(session("a", state: .working), session("b"))
        board.ask("b", now: now)
        board.show(scan(session("b", state: .working), session("a")), now: now)
        #expect(board.rows.map(\.id) == ["a", "b"])
        board.keep(now: now)
        #expect(board.rows.map(\.id) == ["b", "a"])
    }

    @Test func theSameGoesWhenTheQuestionRunsOut() {
        var board = board(session("a", state: .working), session("b"))
        board.ask("b", now: now)
        board.show(scan(session("b", state: .working), session("a")), now: now)
        board.tick(now: now.addingTimeInterval(30))
        #expect(board.stops.question == nil)
        #expect(board.rows.map(\.id) == ["b", "a"])
    }

    @Test func thePointerStillHoldsTheListAfterTheAnswer() {
        var board = board(session("a", state: .working), session("b"))
        board.hold(true, now: now)
        board.ask("b", now: now)
        board.show(scan(session("b", state: .working), session("a")), now: now)
        board.keep(now: now)
        #expect(board.rows.map(\.id) == ["a", "b"])
        board.hold(false, now: now)
        #expect(board.rows.map(\.id) == ["b", "a"])
    }

    @Test func aChangedSessionLosesItsQuestion() {
        var board = board(session("a"))
        board.ask("a", now: now)
        board.show(scan(session("a", pid: 501)), now: now)
        #expect(board.stops.question == nil)
        #expect(board.stops.notes["a"] == .changed)
    }

    @Test func stopIsHandedOverOnceAndTheRowSaysStoppingUntilItLeaves() {
        var board = board(session("a"))
        board.ask("a", now: now)
        #expect(board.confirm(now: now)?.stop == .process(pid: 500))
        #expect(board.confirm(now: now) == nil)
        board.finished("a", .requested, now: now)
        #expect(board.stops.isStopping("a"))
        board.show(scan(), now: now)
        #expect(board.rows.isEmpty && board.stops.notes.isEmpty)
    }

    @Test func aGoneOrUnknownRowGetsNoQuestion() {
        var board = board(session("a"))
        board.hold(true, now: now)
        board.show(scan(), now: now)
        board.ask("a", now: now)
        board.ask("z", now: now)
        #expect(board.stops.question == nil)
    }

    /// The notice sits above the rows, so it waits while they are held.
    @Test func theNoticeDoesNotPushHeldRows() {
        var board = board(session("a"))
        board.hold(true, now: now)
        board.show(scan(session("a"), unreadable: [.codex]), now: now)
        #expect(board.unreadable.isEmpty)
        board.hold(false, now: now)
        #expect(board.unreadable == [.codex])
    }
}
