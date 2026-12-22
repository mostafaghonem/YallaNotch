import Foundation
import NotchCore
import Testing

struct SessionListTests {
    private func session(_ id: String, _ state: SessionState?, _ seconds: Double, title: String? = nil) -> AgentSession {
        AgentSession(
            id: id, tool: .claude, title: title, folder: nil, state: state, step: nil,
            changedAt: Date(timeIntervalSince1970: seconds), pid: nil)
    }

    @Test func workingThenWaitingThenIdleThenUnknownLatestFirst() {
        let sorted = SessionList.sorted([
            session("unknown", nil, 99), session("idle", .idle, 50), session("old", .working, 1),
            session("waiting", .waiting, 70), session("new", .working, 9),
        ])
        #expect(sorted.map(\.id) == ["new", "old", "waiting", "idle", "unknown"])
    }

    @Test func equalTimesKeepOneOrder() {
        let a = session("a", .idle, 1)
        let b = session("b", .idle, 1)
        #expect(SessionList.sorted([b, a]).map(\.id) == SessionList.sorted([a, b]).map(\.id))
    }

    @Test func repeatedIdsGiveOneRowTheLatest() {
        let sorted = SessionList.sorted([session("a", .idle, 1, title: "old"), session("a", .working, 2, title: "new")])
        #expect(sorted.map(\.title) == ["new"])
    }

    private func ids(_ rows: [SessionRow]) -> [String] { rows.map(\.id) }

    @Test func freeRowsFollowTheOrder() {
        let shown = SessionList.merge(shown: [], fresh: [session("a", .idle, 1)], isHeld: false)
        let next = SessionList.merge(shown: shown, fresh: [session("a", .idle, 1), session("b", .working, 2)], isHeld: false)
        #expect(ids(next) == ["b", "a"])
    }

    @Test func heldRowsStayWhereTheyAre() {
        let shown = SessionList.merge(
            shown: [], fresh: [session("a", .working, 3), session("b", .idle, 2), session("c", .idle, 1)], isHeld: false)
        let next = SessionList.merge(
            shown: shown, fresh: [session("c", .working, 9, title: "changed"), session("d", .working, 8), session("a", .idle, 3)],
            isHeld: true)
        #expect(ids(next) == ["a", "b", "c", "d"])
        #expect(next.map(\.isGone) == [false, true, false, false])
        #expect(next[2].session.title == "changed")
        #expect(next[2].session.state == .working)

        let released = SessionList.merge(
            shown: next, fresh: [session("a", .idle, 3), session("c", .working, 9)], isHeld: false)
        #expect(ids(released) == ["c", "a"])
        #expect(released.allSatisfy { !$0.isGone })
    }

    /// A tool that cannot be read says nothing about its sessions, so none of them has "ended".
    @Test func heldRowsOfAnUnreadableToolKeepTheirPlaceWithoutAState() {
        let shown = SessionList.merge(shown: [], fresh: [session("a", .working, 2), session("b", .idle, 1)], isHeld: false)
        let next = SessionList.merge(shown: shown, fresh: [], isHeld: true, unreadable: [.claude])
        #expect(ids(next) == ["a", "b"])
        #expect(next.map(\.isGone) == [false, false])
        #expect(next.map(\.session.state) == [nil, nil])
        #expect(next.map(\.session.step) == [nil, nil])
        // Another tool's failure says nothing about these.
        let other = SessionList.merge(shown: shown, fresh: [], isHeld: true, unreadable: [.codex])
        #expect(other.map(\.isGone) == [true, true])
    }

    @Test func aRowThatComesBackIsLiveAgain() {
        var rows = SessionList.merge(shown: [], fresh: [session("a", .idle, 1)], isHeld: false)
        rows = SessionList.merge(shown: rows, fresh: [], isHeld: true)
        rows = SessionList.merge(shown: rows, fresh: [session("a", .idle, 1)], isHeld: true)
        #expect(rows.map(\.isGone) == [false])
    }
}

struct SessionTextTests {
    @Test(arguments: [
        ("Fix the parser", false), ("إصلاح القارئ", true), ("إصلاح parser", true), ("fix القارئ", false),
        ("  12:30 — مراجعة", true), ("12:30", false), ("", false), ("שלום", true), ("🙂 مرحبا", true),
    ])
    func textFollowsItsFirstStrongLetter(text: String, isRightToLeft: Bool) {
        #expect(TextDirection.isRightToLeft(text) == isRightToLeft)
    }
}

struct ProcessAncestryTests {
    @Test func walksUpUntilTheSystem() {
        let parents: [Int32: Int32] = [40: 30, 30: 20, 20: 1]
        #expect(ProcessAncestry.chain(from: 40) { parents[$0] } == [40, 30, 20])
    }

    @Test func stopsAtALoopAndAtNothing() {
        let parents: [Int32: Int32] = [40: 30, 30: 40]
        #expect(ProcessAncestry.chain(from: 40) { parents[$0] } == [40, 30])
        #expect(ProcessAncestry.chain(from: 1) { _ in 1 } == [])
        #expect(ProcessAncestry.chain(from: 0) { _ in nil } == [])
        #expect(ProcessAncestry.chain(from: 40) { _ in nil } == [40])
    }

    @Test func readsARealParent() {
        #expect(ProcessAncestry.parent(of: ProcessInfo.processInfo.processIdentifier) != nil)
        #expect(ProcessAncestry.parent(of: -5) == nil)
    }
}
