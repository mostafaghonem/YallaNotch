import Darwin
import Foundation
@testable import NotchCore
import Testing

private let clicked = Date(timeIntervalSince1970: 1_797_936_000)

private actor FakeList: ClaudeStopListing {
    var answer: ClaudeListingAnswer
    let program: URL?
    private(set) var asked = 0
    private let delay: Duration

    init(_ agents: [ClaudeAgent], program: URL? = nil, delay: Duration = .zero) {
        answer = .agents(agents)
        self.program = program
        self.delay = delay
    }

    init(answer: ClaudeListingAnswer) {
        self.answer = answer
        program = nil
        delay = .zero
    }

    func listing() async -> (answer: ClaudeListingAnswer, program: URL?) {
        asked += 1
        try? await Task.sleep(for: delay)
        return (answer, program)
    }
}

/// Never signals anything: it only writes down what it was asked.
private final class FakeProcesses: ProcessLooking, @unchecked Sendable {
    // Safe: each test reads and writes it only around one awaited call of the stopper.
    private(set) var signalled: [Int32] = []
    var running: [Int32: ProcessFacts]
    var answer: Int32 = 0

    init(_ running: [Int32: ProcessFacts]) { self.running = running }

    func facts(of pid: Int32) -> ProcessFacts? { running[pid] }

    func askToEnd(_ pid: Int32) -> Int32 {
        signalled.append(pid)
        return answer
    }
}

private func facts(
    user: uid_t = 501, started: TimeInterval = -60, executable: String = "/made/up/claude",
    arguments: [String] = ["claude"]
) -> ProcessFacts {
    ProcessFacts(
        user: user, startedAt: clicked.addingTimeInterval(started), executable: executable, arguments: arguments)
}

private func agent(_ id: String, _ stop: SessionStop?) -> ClaudeAgent {
    ClaudeAgent(id: id, title: "Made up", folder: nil, state: .idle, pid: nil, startedAt: nil, stop: stop)
}

private func session(_ id: String, _ stop: SessionStop?, tool: AgentTool = .claude) -> AgentSession {
    AgentSession(
        id: "\(tool.rawValue):\(id)", tool: tool, title: "Made up", folder: nil, state: .idle, step: nil,
        changedAt: clicked, pid: nil, stop: stop)
}

struct SessionStopperTests {
    private func stopper(_ list: FakeList, _ processes: FakeProcesses) -> SessionStopper {
        SessionStopper(
            home: FileManager.default.temporaryDirectory, claude: list, processes: processes, user: 501,
            ownProcesses: [900, 800], now: { clicked })
    }

    @Test func aClaudeProcessIsAskedToEndOnce() async {
        let processes = FakeProcesses([500: facts()])
        let stop = SessionStop.process(pid: 500)
        let result = await stopper(FakeList([agent("a", stop)]), processes).stop(session("a", stop))
        #expect(result == .requested)
        #expect(processes.signalled == [500])
    }

    @Test(arguments: [
        ("another user", facts(user: 0)),
        ("started after the click", facts(started: 1)),
        ("started at the click", facts(started: 0)),
        ("not Claude", facts(executable: "/bin/sleep", arguments: ["sleep", "5"])),
        ("the desktop app", facts(executable: "/Applications/Claude.app/Contents/MacOS/Claude", arguments: ["Claude"])),
        ("nothing known of it", facts(executable: "", arguments: [])),
    ])
    func aProcessThatIsNotTheSessionIsLeftAlone(why: String, facts: ProcessFacts) async {
        let processes = FakeProcesses([500: facts])
        let stop = SessionStop.process(pid: 500)
        let result = await stopper(FakeList([agent("a", stop)]), processes).stop(session("a", stop))
        #expect(result == .changed, "\(why)")
        #expect(processes.signalled.isEmpty, "\(why)")
    }

    /// This app and what started it, and every number that is not one ordinary process. None
    /// reaches the signal, even where it looks like Claude.
    @Test(arguments: [900, 800, 1, 0, -1, -500] as [Int32])
    func neverItselfItsParentOrAGroup(pid: Int32) async {
        let processes = FakeProcesses([pid: facts()])
        let stop = SessionStop.process(pid: pid)
        let result = await stopper(FakeList([agent("a", stop)]), processes).stop(session("a", stop))
        #expect(result == .failed)
        #expect(processes.signalled.isEmpty)
    }

    @Test func aSessionNoLongerListedIsAlreadyGone() async {
        let processes = FakeProcesses([500: facts()])
        let result = await stopper(FakeList([agent("b", .process(pid: 500))]), processes)
            .stop(session("a", .process(pid: 500)))
        #expect(result == .alreadyGone)
        #expect(processes.signalled.isEmpty)
    }

    @Test(arguments: [ClaudeListingAnswer.unreadable, .notInstalled])
    func withoutAListNothingIsStopped(answer: ClaudeListingAnswer) async {
        let processes = FakeProcesses([500: facts()])
        let result = await stopper(FakeList(answer: answer), processes).stop(session("a", .process(pid: 500)))
        #expect(result == .failed)
        #expect(processes.signalled.isEmpty)
    }

    @Test(arguments: [SessionStop.process(pid: 501), .background(id: "abc"), nil])
    func aSessionThatIsStoppedAnotherWayNowIsLeftAlone(current: SessionStop?) async {
        let processes = FakeProcesses([500: facts(), 501: facts()])
        let result = await stopper(FakeList([agent("a", current)]), processes)
            .stop(session("a", .process(pid: 500)))
        #expect(result == .changed)
        #expect(processes.signalled.isEmpty)
    }

    @Test func theSessionSeenIsFoundAmongTwoWithItsName() async {
        let processes = FakeProcesses([500: facts(), 501: facts()])
        let list = FakeList([agent("a", .process(pid: 501)), agent("a", .process(pid: 500))])
        #expect(await stopper(list, processes).stop(session("a", .process(pid: 500))) == .requested)
        #expect(processes.signalled == [500])
    }

    @Test func codexAndSessionsWithoutAWayAreNeverStopped() async {
        let processes = FakeProcesses([500: facts()])
        let list = FakeList([agent("a", .process(pid: 500))])
        let stopper = stopper(list, processes)
        #expect(await stopper.stop(session("a", nil)) == .failed)
        #expect(await stopper.stop(session("a", .process(pid: 500), tool: .codex)) == .failed)
        #expect(processes.signalled.isEmpty)
        #expect(await list.asked == 0)
    }

    @Test(arguments: [(ESRCH, SessionStopResult.alreadyGone), (EPERM, .failed)])
    func aRefusedSignalSaysWhy(error: Int32, expected: SessionStopResult) async {
        let processes = FakeProcesses([500: facts()])
        processes.answer = error
        let stop = SessionStop.process(pid: 500)
        #expect(await stopper(FakeList([agent("a", stop)]), processes).stop(session("a", stop)) == expected)
    }

    @Test func aProcessThatIsNotThereIsAlreadyGone() async {
        let processes = FakeProcesses([:])
        let stop = SessionStop.process(pid: 500)
        let result = await stopper(FakeList([agent("a", stop)]), processes).stop(session("a", stop))
        #expect(result == .alreadyGone)
        #expect(processes.signalled.isEmpty)
    }

    @Test func twoCallsForOneSessionMakeOneStop() async {
        let processes = FakeProcesses([500: facts()])
        let stop = SessionStop.process(pid: 500)
        let list = FakeList([agent("a", stop)], delay: .milliseconds(200))
        let stopper = stopper(list, processes)
        let row = session("a", stop)
        async let first = stopper.stop(row)
        async let second = stopper.stop(row)
        let results = await [first, second]
        #expect(results == [.requested, .requested])
        #expect(processes.signalled == [500])
        #expect(await list.asked == 1)
        // Once it is over, the owner may try again.
        _ = await stopper.stop(row)
        #expect(processes.signalled == [500, 500])
    }

    // MARK: - A background session, with a stand-in for `claude`

    private func program(_ box: SessionSandbox, _ path: String, _ body: String) throws -> URL {
        let url = try box.write(path, "#!/bin/sh\n" + body + "\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path(percentEncoded: false))
        return url
    }

    private func stopBackground(
        _ box: SessionSandbox, _ program: URL, id: String = "ab12_c-d", limit: Duration = .seconds(10)
    ) async -> (SessionStopResult, [Int32]) {
        let processes = FakeProcesses([:])
        let stop = SessionStop.background(id: id)
        let stopper = SessionStopper(
            home: box.home, claude: FakeList([agent("a", stop)], program: program), processes: processes,
            limit: limit, now: { clicked })
        let result = await stopper.stop(session("a", stop))
        return (result, processes.signalled)
    }

    /// The arguments as they arrive, and a write, which the list's sandbox would refuse.
    @Test func runsStopWithTheShortIdAsItsOwnArgument() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let fake = try program(box, "bin/claude", #"printf '%s\n' "$#" "$@" > "$HOME/asked""#)
        // A space and a semicolon would be split or run by a shell. The parser never lets such an id through.
        let (result, signalled) = await stopBackground(box, fake, id: "ab; echo no")
        #expect(result == .requested)
        #expect(signalled.isEmpty)
        #expect(try String(contentsOf: box.url("asked"), encoding: .utf8) == "2\nstop\nab; echo no\n")
    }

    /// The command has to find its supervisor, so it gets the app's temporary folder. The list does not.
    @Test func onlyStopGetsTheTemporaryFolder() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let fake = try program(box, "bin/claude", #"""
            [ "$1" = stop ] && { echo "$TMPDIR" > "$HOME/stop-tmpdir"; exit 0; }
            echo "[{\"sessionId\":\"a\",\"id\":\"short1\",\"kind\":\"background\",\"name\":\"tmp=$TMPDIR\"}]"
            """#)
        let command = ClaudeCommand(home: box.home, candidates: [fake])
        #expect(await command.listing().answer.titles == ["tmp="])
        let stopper = SessionStopper(
            home: box.home, claude: command, processes: FakeProcesses([:]), now: { clicked })
        #expect(await stopper.stop(session("a", .background(id: "short1"))) == .requested)
        #expect(try String(contentsOf: box.url("stop-tmpdir"), encoding: .utf8) == NSTemporaryDirectory() + "\n")
    }

    @Test func aStopThatExitsWithAnErrorHasFailed() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        #expect(await stopBackground(box, try program(box, "bin/claude", "exit 1")).0 == .failed)
    }

    @Test func aStopThatHangsIsGivenUpAtTheLimit() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let fake = try program(box, "bin/claude", "exec /bin/sleep 30")
        let started = ContinuousClock.now
        #expect(await stopBackground(box, fake, limit: .seconds(1)).0 == .failed)
        #expect(started.duration(to: .now) < .seconds(5))
    }

    @Test func aProgramThatCannotRunHasFailed() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        #expect(await stopBackground(box, box.url("nowhere/claude")).0 == .failed)
    }

    /// The program that lists is the one that stops. Both are stand-ins.
    @Test func stopsWithTheProgramThatGaveTheList() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let old = try program(box, "old/claude", "exit 1")
        let new = try program(box, "new/claude", #"""
            [ "$1" = stop ] && { echo "$2" > "$HOME/stopped"; exit 0; }
            echo '[{"sessionId":"a","id":"short1","kind":"background","state":"working"}]'
            """#)
        let command = ClaudeCommand(home: box.home, candidates: [old, new])
        let stopper = SessionStopper(
            home: box.home, claude: command, processes: FakeProcesses([:]), now: { clicked })
        let row = session("a", .background(id: "short1"))
        // The first answer is from the broken one, so nothing is stopped.
        #expect(await stopper.stop(row) == .failed)
        #expect(await stopper.stop(row) == .requested)
        #expect(try String(contentsOf: box.url("stopped"), encoding: .utf8) == "short1\n")
    }
}

private extension ClaudeListingAnswer {
    var titles: [String?]? {
        if case .agents(let agents) = self { agents.map(\.title) } else { nil }
    }
}
