import Foundation
@testable import NotchCore
import Testing

/// How each entry of the list can be stopped, and that the scanner passes it on.
struct SessionStopParsingTests {
    private func stop(_ entry: [String: Any]) throws -> SessionStop? {
        let data = try JSONSerialization.data(withJSONObject: [entry])
        return try #require(ClaudeAgents.parse(data)).first?.stop
    }

    @Test func aBackgroundSessionWithAShortIdIsStoppedByIt() throws {
        #expect(try stop(["sessionId": "long", "id": "ab12_c-d", "kind": "background"]) == .background(id: "ab12_c-d"))
    }

    @Test func anInteractiveSessionWithAProcessIsStoppedThroughIt() throws {
        #expect(try stop(["sessionId": "long", "pid": 512, "kind": "interactive"]) == .process(pid: 512))
    }

    @Test func everythingElseCannotBeStopped() throws {
        let entries: [[String: Any]] = [
            ["sessionId": "a", "kind": "background"],
            ["sessionId": "a", "kind": "background", "pid": 512],
            ["sessionId": "a", "kind": "background", "id": "-rf"],
            ["sessionId": "a", "kind": "background", "id": "--all"],
            ["sessionId": "a", "kind": "background", "id": ""],
            ["sessionId": "a", "kind": "background", "id": "a b"],
            ["sessionId": "a", "kind": "background", "id": "a\nb"],
            ["sessionId": "a", "kind": "background", "id": "a;b"],
            ["sessionId": "a", "kind": "background", "id": "../a"],
            ["sessionId": "a", "kind": "background", "id": "é1"],
            ["sessionId": "a", "kind": "background", "id": 12],
            ["sessionId": "a", "kind": "interactive"],
            ["sessionId": "a", "kind": "interactive", "pid": 1],
            ["sessionId": "a", "kind": "interactive", "pid": 0],
            ["sessionId": "a", "kind": "interactive", "pid": -500],
            ["sessionId": "a", "kind": "daemon", "pid": 512, "id": "ab"],
            ["sessionId": "a", "pid": 512, "id": "ab"],
            // Without its own id an entry cannot be found again.
            ["kind": "interactive", "pid": 512],
            ["kind": "background", "id": "ab"],
        ]
        for entry in entries { #expect(try stop(entry) == nil, "\(entry)") }
    }

    @Test func aStoppedEntryIsNoRunningSession() throws {
        let output = Data("""
            [{"sessionId":"a","state":"stopped","kind":"background","id":"a1"},
             {"sessionId":"b","state":"done"},{"sessionId":"c","state":"failed"}]
            """.utf8)
        #expect(ClaudeAgents.parse(output)?.map(\.id) == ["b", "c"])
    }

    /// The last session was stopped: the list was read, and it is empty.
    @Test func onlyStoppedEntriesAreAnEmptyList() {
        #expect(ClaudeAgents.parse(Data(#"[{"sessionId":"a","state":"stopped"},{"state":"stopped"}]"#.utf8)) == [])
        #expect(ClaudeAgents.parse(Data(#"[{"state":"stopped"},{"other":1}]"#.utf8)) == nil)
    }

    @Test func theRowCarriesItAlsoWhenNothingElseIsKnown() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let now = Date(timeIntervalSince1970: 1_797_936_000)
        let scanner = SessionScanner(home: box.home, claude: OneAgent())
        let session = try #require(await scanner.read(now: now).sessions.first)
        #expect(session.stop == .process(pid: 512))
        let held = SessionList.merge(
            shown: [SessionRow(session: session)], fresh: [], isHeld: true, unreadable: [.claude])
        #expect(held.first?.session.stop == .process(pid: 512))
    }
}

private struct OneAgent: ClaudeListing {
    func agents() async -> ClaudeListingAnswer {
        .agents([ClaudeAgent(
            id: "a", title: nil, folder: nil, state: nil, pid: 512, startedAt: nil, stop: .process(pid: 512))])
    }
}
