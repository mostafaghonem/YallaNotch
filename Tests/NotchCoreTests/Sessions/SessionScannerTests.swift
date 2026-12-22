import Foundation
@testable import NotchCore
import Testing

/// Answers in turn what it was given, then repeats the last.
private actor FakeClaude: ClaudeListing {
    private var answers: [ClaudeListingAnswer]
    init(_ answers: ClaudeListingAnswer...) { self.answers = answers }
    func agents() -> ClaudeListingAnswer { answers.count > 1 ? answers.removeFirst() : answers[0] }
}

struct SessionScannerTests {
    private let now = Date(timeIntervalSince1970: 1_797_936_000)

    private func agent(_ id: String, _ state: SessionState?, pid: Int32? = 7) -> ClaudeAgent {
        ClaudeAgent(id: id, title: "Made up \(id)", folder: "garden", state: state, pid: pid, startedAt: now.addingTimeInterval(-500))
    }

    private func scanner(_ sandbox: SessionSandbox, _ claude: any ClaudeListing) -> SessionScanner {
        SessionScanner(home: sandbox.home, claude: claude)
    }

    @Test func aWorkingClaudeSessionHasTheLineFromItsTranscript() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try box.write(".claude/projects/-made-up/a.jsonl", Lines.toolUse("Bash", description: "Count the trees"),
                      changed: now.addingTimeInterval(-3))
        try box.write(".claude/projects/-made-up/b.jsonl", Lines.toolUse("Read"), changed: now.addingTimeInterval(-9))
        let scan = await scanner(box, FakeClaude(.agents([agent("a", .working), agent("b", .idle)]))).read(now: now)
        #expect(scan.sessions.map(\.id) == ["claude:a", "claude:b"])
        #expect(scan.sessions.map(\.step) == [.described("Count the trees"), nil])
        #expect(scan.sessions[0].changedAt == now.addingTimeInterval(-3))
        #expect(scan.sessions[0].title == "Made up a")
        #expect(scan.sessions[0].folder == "garden")
        #expect(scan.sessions[0].pid == 7)
        #expect(scan.unreadable == [])
    }

    @Test func withoutATranscriptTheRowHasNoLine() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let scan = await scanner(box, FakeClaude(.agents([agent("a", .working), agent("../../x", .working)]))).read(now: now)
        #expect(scan.sessions.map(\.step) == [nil, nil])
        #expect(scan.sessions[0].changedAt == now.addingTimeInterval(-500))
    }

    /// The id becomes part of a path: one that climbs out of the projects folder finds no transcript.
    @Test func anIdThatClimbsOutOfTheProjectsFolderFindsNoTranscript() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try box.write(".claude/projects/p/a.jsonl", "")
        try box.write(".claude/projects/outside.jsonl", Lines.toolUse("Bash", description: "Made up step"),
                      changed: now.addingTimeInterval(-3))
        let scan = await scanner(box, FakeClaude(.agents([agent("../outside", .working)]))).read(now: now)
        #expect(scan.sessions.map(\.id) == ["claude:../outside"])
        #expect(scan.sessions[0].step == nil)
        #expect(scan.sessions[0].changedAt == now.addingTimeInterval(-500))
    }

    @Test func aMovedSessionIsReadFromItsNewestFile() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try box.write(".claude/projects/old/a.jsonl", Lines.toolUse("Read"), changed: now.addingTimeInterval(-90))
        try box.write(".claude/projects/new/a.jsonl", Lines.toolUse("Edit"), changed: now)
        let scan = await scanner(box, FakeClaude(.agents([agent("a", .working)]))).read(now: now)
        #expect(scan.sessions.map(\.step) == [.editing])
    }

    @Test func onlyTheTailOfAHugeTranscriptIsReadAndTheLineIsRemembered() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let path = ".claude/projects/p/a.jsonl"
        let filler = Lines.json(["type": "system", "content": String(repeating: "x", count: 4000)])
        try box.write(path, Lines.toolUse("Read") + String(repeating: filler, count: 100))
        let reader = scanner(box, FakeClaude(.agents([agent("a", .working)])))
        // The step is further back than the tail on the first visit: no line rather than a guess.
        #expect(await reader.read(now: now).sessions[0].step == nil)

        try box.append(path, Lines.toolUse("Edit"))
        #expect(await reader.read(now: now).sessions[0].step == .editing)
        // It falls out of the tail bit by bit, and nothing newer has come: still the latest step.
        for _ in 0..<80 {
            try box.append(path, filler)
            #expect(await reader.read(now: now).sessions[0].step == .editing)
        }
        // A jump larger than the tail could hide a newer step.
        try box.append(path, String(repeating: filler, count: 100))
        #expect(await reader.read(now: now).sessions[0].step == nil)
    }

    @Test func aLineLongerThanTheTailGivesNothing() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try box.write(".claude/projects/p/a.jsonl",
                      Lines.toolUse("Read") + Lines.toolUse("Bash", description: String(repeating: "y", count: 400_000)))
        let scan = await scanner(box, FakeClaude(.agents([agent("a", .working)]))).read(now: now)
        #expect(scan.sessions[0].step == nil)
    }

    @Test func aHalfWrittenLineIsReadOnceItIsWhole() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let path = ".claude/projects/p/a.jsonl"
        let next = Lines.toolUse("Edit")
        try box.write(path, Lines.toolUse("Read") + next.prefix(40))
        let reader = scanner(box, FakeClaude(.agents([agent("a", .working)])))
        #expect(await reader.read(now: now).sessions[0].step == .reading)
        try box.append(path, String(next.dropFirst(40)))
        #expect(await reader.read(now: now).sessions[0].step == .editing)
    }

    @Test func aReplacedFileIsReadAnew() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let path = ".claude/projects/p/a.jsonl"
        try box.write(path, Lines.toolUse("Read"))
        let reader = scanner(box, FakeClaude(.agents([agent("a", .working)])))
        #expect(await reader.read(now: now).sessions[0].step == .reading)
        try FileManager.default.removeItem(at: box.url(path))
        try box.write(path, Lines.json(["type": "system"]))
        #expect(await reader.read(now: now).sessions[0].step == nil)
    }

    @Test func oneBadAnswerKeepsTheLastRowsAndThreeSayItCannotBeRead() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let reader = scanner(box, FakeClaude(.agents([agent("a", .idle)]), .unreadable))
        #expect(await reader.read(now: now).sessions.count == 1)
        for _ in 0..<2 {
            let scan = await reader.read(now: now)
            #expect(scan.sessions.count == 1)
            #expect(scan.unreadable == [])
        }
        let scan = await reader.read(now: now)
        #expect(scan.sessions == [])
        #expect(scan.unreadable == [.claude])
    }

    @Test func neverReadIsSaidAtOnceAndNotInstalledIsNot() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        #expect(await scanner(box, FakeClaude(.unreadable)).read(now: now).unreadable == [.claude])
        #expect(await scanner(box, FakeClaude(.notInstalled)).read(now: now) == SessionScan(sessions: [], unreadable: []))
    }

    private func rollout(_ box: SessionSandbox, _ id: String, day: String = "2026/12/22", _ text: String, changed: Date) throws {
        try box.write(".codex/sessions/\(day)/rollout-\(id).jsonl", text, changed: changed)
    }

    @Test func codexRows() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try box.write(".codex/session_index.jsonl", Lines.codexIndex("run", "Made up run") + Lines.codexIndex("done", "Made up done"))
        try rollout(box, "run", Lines.codexMeta(id: "run", cwd: "/x/orchard") + Lines.event("task_started")
            + Lines.codexCall("exec_command"), changed: now.addingTimeInterval(-5))
        // Resumed from an old day's folder.
        try rollout(box, "done", day: "2026/01/02", Lines.codexMeta(id: "done") + Lines.event("task_started")
            + Lines.event("task_complete"), changed: now.addingTimeInterval(-60))
        try rollout(box, "stale", Lines.codexMeta(id: "stale") + Lines.event("task_started"), changed: now.addingTimeInterval(-700))
        try rollout(box, "sub", Lines.codexMeta(id: "sub", thread: "subagent"), changed: now)
        try rollout(box, "old", Lines.codexMeta(id: "old"), changed: now.addingTimeInterval(-13 * 3600))
        try box.write(".codex/sessions/2026/12/22/rollout-z.jsonl.zst", "not text", changed: now)
        let scan = await scanner(box, FakeClaude(.notInstalled)).read(now: now)
        #expect(scan.sessions.map(\.id) == ["codex:run", "codex:done", "codex:stale"])
        #expect(scan.sessions.map(\.title) == ["Made up run", "Made up done", nil])
        #expect(scan.sessions.map(\.state) == [.working, .idle, nil])
        #expect(scan.sessions.map(\.step) == [.running, nil, nil])
        #expect(scan.sessions[0].folder == "orchard")
        #expect(scan.sessions[0].pid == nil)
        #expect(scan.unreadable == [])
    }

    @Test func aLongCodexTurnStaysWorkingWhileItsStartFallsOutOfTheTail() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let path = ".codex/sessions/2026/12/22/rollout-a.jsonl"
        let filler = Lines.json(["type": "event_msg", "payload": ["type": "token_count", "x": String(repeating: "x", count: 4000)]])
        try box.write(path, Lines.codexMeta(id: "a") + Lines.event("task_started"), changed: now)
        let reader = scanner(box, FakeClaude(.notInstalled))
        #expect(await reader.read(now: now).sessions[0].state == .working)
        for _ in 0..<80 {
            try box.append(path, filler, changed: now)
            #expect(await reader.read(now: now).sessions[0].state == .working)
        }
    }

    @Test func codexInAFormatThatCannotBeReadSaysSo() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try rollout(box, "a", Lines.json(["type": "something_else"]), changed: now)
        let scan = await scanner(box, FakeClaude(.notInstalled)).read(now: now)
        #expect(scan == SessionScan(sessions: [], unreadable: [.codex]))
    }

    @Test func aJustStartedCodexFileIsNotAFailure() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try rollout(box, "a", "{\"type\":\"session_me", changed: now)
        #expect(await scanner(box, FakeClaude(.notInstalled)).read(now: now) == SessionScan(sessions: [], unreadable: []))
    }

    @Test func readingLeavesEveryFileAsItWas() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        try box.write(".claude/projects/p/a.jsonl", Lines.toolUse("Read"), changed: now)
        try rollout(box, "b", Lines.codexMeta(id: "b"), changed: now)
        func listing() throws -> [String] {
            try FileManager.default.subpathsOfDirectory(atPath: box.home.path(percentEncoded: false)).sorted().map {
                let attributes = try FileManager.default.attributesOfItem(atPath: box.url($0).path(percentEncoded: false))
                return "\($0) \(attributes[.size] ?? "") \(attributes[.modificationDate] ?? "")"
            }
        }
        let before = try listing()
        _ = await scanner(box, FakeClaude(.agents([agent("a", .working)]))).read(now: now)
        #expect(try listing() == before)
    }
}
