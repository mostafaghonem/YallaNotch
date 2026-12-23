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

    /// The fixed places in the temporary home, and the newest nvm version, by date.
    @Test func looksInTheFixedPlacesNewestInstalledFirst() throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let now = Date(timeIntervalSince1970: 1_797_936_000)
        let local = try program(box, ".local/bin/claude", "true")
        let folder = try program(box, ".claude/local/claude", "true")
        _ = try program(box, ".nvm/versions/node/v9.1.0/bin/claude", "true")
        let nvm = try program(box, ".nvm/versions/node/v22.3.0/bin/claude", "true")
        _ = try program(box, ".nvm/versions/node/v18.0.0/bin/claude", "true")
        for file in [local, folder, nvm] { try box.touch(file, now) }
        // The places under the real home (Homebrew, /usr/local) are left out: they may exist on this Mac.
        func inTheHome() -> [String] {
            let home = box.home.path(percentEncoded: false)
            return ClaudeLocator.candidates(home: box.home).map { $0.path(percentEncoded: false) }
                .filter { $0.hasPrefix(home) }
        }
        #expect(inTheHome() == [local, folder, nvm].map { $0.path(percentEncoded: false) })
        try box.touch(nvm, now.addingTimeInterval(100))
        #expect(inTheHome() == [nvm, local, folder].map { $0.path(percentEncoded: false) })
    }

    @Test func newestFirstPutsTheNewestProgramFirst() throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let now = Date(timeIntervalSince1970: 1_797_936_000)
        let middle = try program(box, "middle/claude", "true")
        let oldest = try program(box, "oldest/claude", "true")
        let newest = try program(box, "newest/claude", "true")
        try box.touch(middle, now.addingTimeInterval(-60))
        try box.touch(oldest, now.addingTimeInterval(-600))
        try box.touch(newest, now)
        #expect(ClaudeLocator.newestFirst([oldest, middle, newest]) == [newest, middle, oldest])
    }

    /// A link has the date of the file it points to, not its own.
    @Test func aSymbolicLinkCountsWithTheFileItPointsTo() throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let now = Date(timeIntervalSince1970: 1_797_936_000)
        let target = try program(box, "old/claude", "true")
        let regular = try program(box, "middle/claude", "true")
        try box.touch(target, now.addingTimeInterval(-600))
        try box.touch(regular, now.addingTimeInterval(-60))
        let link = box.url("link/claude")
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        // The link was made just now, so its own date would put it first.
        #expect(ClaudeLocator.newestFirst([link, regular]) == [regular, link])
    }

    @Test func aFileThatIsNotExecutableOrMissingIsLeftOut() throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let now = Date(timeIntervalSince1970: 1_797_936_000)
        let runnable = try program(box, "runs/claude", "true")
        let plain = try box.write("plain/claude", "not a program\n", changed: now)
        let missing = box.url("nowhere/claude")
        try box.touch(runnable, now.addingTimeInterval(-60))
        #expect(ClaudeLocator.newestFirst([plain, missing, runnable]) == [runnable])
    }

    @Test func equalDatesKeepTheInputOrder() throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let now = Date(timeIntervalSince1970: 1_797_936_000)
        let first = try program(box, "first/claude", "true")
        let second = try program(box, "second/claude", "true")
        let third = try program(box, "third/claude", "true")
        for file in [first, second, third] { try box.touch(file, now) }
        #expect(ClaudeLocator.newestFirst([third, first, second]) == [third, first, second])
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

    /// One asked for while another runs waits for it, so there are never two programs at a time.
    @Test func listingsNeverOverlap() async throws {
        let box = try SessionSandbox()
        defer { box.remove() }
        let slow = try program(box, "claude", "sleep 0.4; echo '[]'")
        let command = ClaudeCommand(home: box.home, candidates: [slow])
        let started = ContinuousClock.now
        async let first = command.agents()
        async let second = command.agents()
        #expect(await [first, second] == [.agents([]), .agents([])])
        #expect(started.duration(to: .now) >= .milliseconds(800))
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
