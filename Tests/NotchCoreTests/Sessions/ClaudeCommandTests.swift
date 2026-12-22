import Foundation
@testable import NotchCore
import Testing

/// Runs made-up programs in a temporary folder, never the real `claude`.
struct ClaudeCommandTests {
    private func program(_ box: SessionSandbox, _ path: String, _ body: String) throws -> URL {
        let url = try box.write(path, "#!/bin/sh\n" + body + "\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path(percentEncoded: false))
        return url
    }

    private func isAlive(_ box: SessionSandbox, _ pidFile: String) throws -> Bool {
        let text = try String(contentsOf: box.url(pidFile), encoding: .utf8)
        let pid = try #require(Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        return kill(pid, 0) == 0
    }

    @Test func looksInTheFixedPlacesNewestNvmFirst() throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        for version in ["v9.1.0", "v22.3.0", "v18.0.0"] {
            _ = try program(box, ".nvm/versions/node/\(version)/bin/claude", "true")
        }
        let paths = ClaudeLocator.candidates(home: box.home).map { $0.path(percentEncoded: false) }
        let home = box.home.path(percentEncoded: false)
        #expect(paths == [
            "\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
            "\(home)/.claude/local/claude", "\(home)/.nvm/versions/node/v22.3.0/bin/claude",
        ].map { $0.replacingOccurrences(of: "//", with: "/") })
    }

    @Test func readsTheAnswerAfterANotice() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let fake = try program(box, "claude", #"echo 'a notice'; [ "$1 $2" = "agents --json" ] && echo '[{"sessionId":"a"}]'"#)
        let command = ClaudeCommand(home: box.home, candidates: [fake])
        guard case .agents(let agents) = await command.agents() else {
            Issue.record("no answer")
            return
        }
        #expect(agents.map(\.id) == ["a"])
    }

    @Test func runsWithASmallEnvironment() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let fake = try program(box, "claude", #"echo "[{\"sessionId\":\"$DISABLE_AUTOUPDATER-$(env | grep -c ^SWIFT)-$HOME\"}]""#)
        guard case .agents(let agents) = await ClaudeCommand(home: box.home, candidates: [fake]).agents() else {
            Issue.record("no answer")
            return
        }
        #expect(agents.map(\.id) == ["1-0-" + box.home.path(percentEncoded: false)])
    }

    /// The command may not write: the system refuses, whatever it tries.
    @Test func theCommandCannotWriteAnywhere() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let fake = try program(box, "claude", #"touch "$HOME/written" 2>/dev/null; echo x > "$HOME/also" 2>/dev/null; echo '[]'"#)
        #expect(await ClaudeCommand(home: box.home, candidates: [fake]).agents() == .agents([]))
        #expect(!FileManager.default.fileExists(atPath: box.url("written").path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: box.url("also").path(percentEncoded: false)))
    }

    @Test func aHangIsStoppedAtTheLimitAndLeavesNothing() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        // Ignores the polite signal too. The sandbox refuses it a pid file, so it says its pid.
        let fake = try program(box, "claude", #"trap '' TERM; echo "pid $$"; exec sleep 30"#)
        let started = ContinuousClock.now
        let output = await TimedCommand.run([fake.path(percentEncoded: false)], environment: [:], limit: .seconds(1))
        #expect(started.duration(to: .now) < .seconds(4))
        let text = String(decoding: output.data, as: UTF8.self)
        #expect(!output.finished)
        let pid = try #require(Int32(text.split(separator: " ").last?.trimmingCharacters(in: .newlines) ?? ""))
        #expect(kill(pid, 0) != 0)
    }

    @Test func cancellingStopsTheProgramBeforeItReturns() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let fake = try program(box, "claude", "echo $$ > \(box.url("pid").path(percentEncoded: false)); exec sleep 30")
        let run = Task { await TimedCommand.run([fake.path(percentEncoded: false)], environment: [:], limit: .seconds(20)) }
        while !FileManager.default.fileExists(atPath: box.url("pid").path(percentEncoded: false)) {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))
        let started = ContinuousClock.now
        run.cancel()
        _ = await run.value
        #expect(started.duration(to: .now) < .seconds(3))
        #expect(try !isAlive(box, "pid"))
    }

    @Test func endlessOutputIsCutOff() async {
        let output = await TimedCommand.run(["/usr/bin/yes"], environment: [:], limit: .seconds(10))
        #expect(!output.finished)
        #expect(output.data.count < 6 << 20)
    }

    @Test func aBrokenFirstCandidateGivesWayToTheNext() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let old = try program(box, "old/claude", "echo 'unknown option' >&2; exit 1")
        let new = try program(box, "new/claude", "echo '[]'")
        let command = ClaudeCommand(home: box.home, candidates: [old, new])
        #expect(await command.agents() == .unreadable)
        #expect(await command.agents() == .agents([]))
        #expect(await command.agents() == .agents([]))
    }

    @Test func oneFailureDoesNotLeaveAProgramThatWorked() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let flaky = try program(box, "a/claude", #"[ -f "$HOME/fail" ] && exit 1; echo '[]'"#)
        let other = try program(box, "b/claude", #"echo '[{"sessionId":"other"}]'"#)
        let command = ClaudeCommand(home: box.home, candidates: [flaky, other])
        #expect(await command.agents() == .agents([]))
        try box.write("fail", "")
        #expect(await command.agents() == .unreadable)
        try FileManager.default.removeItem(at: box.url("fail"))
        #expect(await command.agents() == .agents([]))
    }

    @Test func missingIsNotInstalledUnlessItsSessionsAreThere() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let command = ClaudeCommand(home: box.home, candidates: [box.url("nowhere/claude")])
        #expect(await command.agents() == .notInstalled)
        try box.write(".claude/projects/p/a.jsonl", "")
        #expect(await command.agents() == .unreadable)
    }
}
