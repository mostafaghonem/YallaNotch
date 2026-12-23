import Darwin
import Foundation
@testable import NotchCore
import Synchronization
import Testing

/// Only processes that these tests start themselves are looked at or signalled.
struct ProcessLookingTests {
    /// A harmless program under this path: a link to `sleep`, which then sees the path as its name.
    private func start(_ box: SessionSandbox, as path: String) throws -> Process {
        let url = box.url(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: URL(filePath: "/bin/sleep"))
        let process = Process()
        process.executableURL = url
        process.arguments = ["30"]
        try process.run()
        return process
    }

    /// The facts once the program has taken over from the launcher.
    private func facts(of process: Process) async throws -> ProcessFacts {
        for _ in 0..<100 {
            if let facts = SystemProcesses().facts(of: process.processIdentifier), facts.arguments.count == 2 {
                return facts
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        return try #require(SystemProcesses().facts(of: process.processIdentifier))
    }

    /// Not `waitUntilExit()`, which waits on the run loop of its thread: after an `await` that can be
    /// another thread than the one that started the process, and the end is then sometimes missed.
    private func waitForEnd(of process: Process) async throws {
        for _ in 0..<250 where process.isRunning { try await Task.sleep(for: .milliseconds(20)) }
        try #require(!process.isRunning)
    }

    @Test func readsAChildOfItsOwn() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let before = Date()
        let child = try start(box, as: "a/claude")
        defer { child.terminate() }
        let facts = try await facts(of: child)
        #expect(facts.user == getuid())
        #expect(facts.startedAt > before.addingTimeInterval(-1) && facts.startedAt < Date().addingTimeInterval(1))
        #expect(facts.executable == "/bin/sleep")
        #expect(facts.arguments.last == "30")
        #expect(facts.arguments.first?.hasSuffix("a/claude") == true)
        #expect(ClaudeCodeProcess.matches(executable: facts.executable, arguments: facts.arguments))
    }

    @Test func aProcessThatEndedIsNotThere() throws {
        let child = Process()
        child.executableURL = URL(filePath: "/usr/bin/true")
        try child.run()
        child.waitUntilExit()
        #expect(SystemProcesses().facts(of: child.processIdentifier) == nil)
    }

    /// Tried against a recorder, never against the system: no signal is sent here.
    @Test func onlyOneOrdinaryProcessCanBeAskedToEnd() {
        let sent = Mutex<[[Int32]]>([])
        let processes = SystemProcesses { pid, signal in
            sent.withLock { $0.append([pid, signal]) }
            return 0
        }
        for pid: Int32 in [1, 0, -1, -500] { #expect(processes.askToEnd(pid) == EINVAL) }
        #expect(sent.withLock { $0 }.isEmpty)
        #expect(processes.askToEnd(500) == 0)
        #expect(sent.withLock { $0 } == [[500, SIGTERM]])
    }

    /// The whole path for a terminal session, with nothing faked but the list: the one process
    /// signalled is a `sleep` that this test started under the name `claude`.
    @Test func endsItsOwnChildNamedClaudeAndLeavesAnyOther() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let claude = try start(box, as: "a/claude")
        let other = try start(box, as: "a/sleeper")
        defer {
            claude.terminate()
            other.terminate()
        }
        _ = try await facts(of: claude)
        _ = try await facts(of: other)
        for (child, expected) in [(other, SessionStopResult.changed), (claude, .requested)] {
            let pid = child.processIdentifier
            try #require(pid > 1)
            let stop = SessionStop.process(pid: pid)
            let list = OneAnswer(agent: ClaudeAgent(
                id: "a", title: nil, folder: nil, state: nil, pid: pid, startedAt: nil, stop: stop))
            let stopper = SessionStopper(home: box.home, claude: list, now: { Date() })
            let row = AgentSession(
                id: "claude:a", tool: .claude, title: nil, folder: nil, state: nil, step: nil, changedAt: Date(),
                pid: pid, stop: stop)
            #expect(await stopper.stop(row) == expected)
        }
        try await waitForEnd(of: claude)
        #expect(claude.terminationReason == .uncaughtSignal && claude.terminationStatus == SIGTERM)
        #expect(other.isRunning)
    }

    @Test(arguments: [
        ("/opt/homebrew/Caskroom/claude-code/2.1.332/claude", ["claude"]),
        ("/Users/x/.local/share/claude/versions/2.1.332", ["claude", "--resume"]),
        ("/Users/x/.local/share/claude/versions/2.1.332", []),
        ("/made/up/other", ["claude"]),
        ("/made/up/other", ["/usr/local/bin/claude"]),
        ("/opt/homebrew/Cellar/node/25/bin/node", ["node", "/opt/homebrew/bin/claude", "--resume"]),
        ("/usr/local/bin/node", ["node", "--no-warnings", "--max-old-space-size=8192", "/a/bin/claude"]),
        ("/a/.bun/bin/bun", ["bun", "/a/bin/claude"]),
        ("/usr/local/bin/node", ["claude"]),
    ])
    func isClaudeCode(executable: String, arguments: [String]) {
        #expect(ClaudeCodeProcess.matches(executable: executable, arguments: arguments))
    }

    @Test(arguments: [
        ("/bin/sleep", ["sleep", "30"]),
        ("/bin/zsh", ["-zsh"]),
        ("/bin/sh", ["/bin/sh", "/a/claude"]),
        ("/Applications/Claude.app/Contents/MacOS/Claude", ["Claude"]),
        ("/a/claude-helper", ["claude-helper"]),
        ("/a/claude/versions/notes", ["x"]),
        ("/a/other/versions/2.1.332", ["x"]),
        ("/a/claude/2.1.332", ["x"]),
        ("/usr/local/bin/node", ["node", "/a/server.js", "claude"]),
        ("/usr/local/bin/node", ["node", "-e", "claude"]),
        ("/usr/local/bin/node", ["node", "--require", "claude", "/a/server.js"]),
        ("/usr/local/bin/node", ["node", "--eval", "claude"]),
        ("/a/bun", ["bun", "run", "claude"]),
        ("/usr/bin/vim", ["vim", "claude"]),
        ("", []),
    ])
    func isNotClaudeCode(executable: String, arguments: [String]) {
        #expect(!ClaudeCodeProcess.matches(executable: executable, arguments: arguments))
    }

    @Test func readsTheArgumentsAndNeverTheEnvironment() {
        var bytes: [UInt8] = [3, 0, 0, 0]
        for part in ["/a/claude", "", "", "claude", "", "-p", "SECRET=1"] { bytes += Array(part.utf8) + [0] }
        let parsed = SystemProcesses.parse(procargs: bytes)
        #expect(parsed.path == "/a/claude")
        #expect(parsed.arguments == ["claude", "", "-p"])
        #expect(SystemProcesses.parse(procargs: [1, 0]) == ("", []))
    }
}

private struct OneAnswer: ClaudeStopListing {
    let agent: ClaudeAgent

    func listing() async -> (answer: ClaudeListingAnswer, program: URL?) { (.agents([agent]), nil) }
}
