import Darwin
import Foundation
import NotchCore
import Testing

/// Runs the real wrapper with a harmless script in place of the adapter. It prints its process id
/// and its arguments, then sleeps. With `stubborn` first it ignores SIGTERM.
private let standIn = """
    $| = 1;
    $SIG{TERM} = 'IGNORE' if ($ARGV[0] // '') eq 'stubborn';
    print "$$\\n";
    print "$_\\n" for @ARGV;
    sleep 60;
    """

private struct Fixture {
    let folder: URL
    let script: String

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "notch wrapper \(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        script = folder.appending(path: "stand in.pl").path(percentEncoded: false)
        try standIn.write(toFile: script, atomically: true, encoding: .utf8)
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}

/// Reads from a pipe without ever blocking for longer than the deadline.
private struct PipeReader {
    let descriptor: Int32
    private(set) var text = ""
    private(set) var reachedEnd = false

    mutating func read(until done: (PipeReader) -> Bool, seconds: Double = 8) {
        let deadline = Date(timeIntervalSinceNow: seconds)
        var buffer = [UInt8](repeating: 0, count: 4096)
        while !done(self), !reachedEnd, Date() < deadline {
            var request = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            guard poll(&request, 1, 50) > 0 else { continue }
            let count = Darwin.read(descriptor, &buffer, buffer.count)
            if count <= 0 {
                reachedEnd = true
            } else {
                text += String(decoding: buffer[..<count], as: UTF8.self)
            }
        }
    }

    var lines: [String] { text.split(separator: "\n").map(String.init) }
}

private func isGone(_ pid: pid_t, within seconds: Double = 8) -> Bool {
    let deadline = Date(timeIntervalSinceNow: seconds)
    while kill(pid, 0) == 0 {
        if Date() > deadline { return false }
        usleep(20_000)
    }
    return true
}

private struct Running {
    let process = Process()
    let input = Pipe()
    let output = Pipe()

    init(_ command: AdapterCommand) throws {
        process.executableURL = URL(filePath: command.executable)
        process.arguments = command.arguments
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    var reader: PipeReader { PipeReader(descriptor: output.fileHandleForReading.fileDescriptor) }

    func closeInput() throws {
        try input.fileHandleForWriting.close()
    }
}

@Suite(.serialized, .timeLimit(.minutes(1)))
struct ShellWrapperTests {
    private func started(_ fixture: Fixture, _ arguments: [String]) throws -> (Running, PipeReader, pid_t) {
        let running = try Running(ShellWrapper.command(running: ["/usr/bin/perl", fixture.script] + arguments))
        var reader = running.reader
        reader.read(until: { $0.lines.count >= arguments.count + 1 })
        let pid = try #require(reader.lines.first.flatMap { pid_t($0) })
        return (running, reader, pid)
    }

    @Test func argumentsAndPathsWithSpacesArriveWhole() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let arguments = ["two words", "$HOME", "a\"quote; echo no", "مرحبا"]
        let (running, reader, pid) = try started(fixture, arguments)
        #expect(Array(reader.lines.dropFirst()) == arguments)
        try running.closeInput()
        #expect(isGone(pid))
        running.process.waitUntilExit()
    }

    @Test func closingThePipeEndsTheChild() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        var (running, reader, pid) = try started(fixture, [])
        // A process started meanwhile must not hold the pipe open.
        let bystander = Process()
        bystander.executableURL = URL(filePath: "/bin/sleep")
        bystander.arguments = ["20"]
        try bystander.run()
        defer { bystander.terminate() }
        let closed = Date()
        try running.closeInput()
        reader.read(until: { _ in false })
        #expect(reader.reachedEnd)
        #expect(isGone(pid))
        #expect(Date().timeIntervalSince(closed) < 1.5)
        running.process.waitUntilExit()
    }

    @Test func aChildThatIgnoresSigtermIsKilled() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let (running, _, pid) = try started(fixture, ["stubborn"])
        try running.closeInput()
        #expect(isGone(pid))
        running.process.waitUntilExit()
    }

    @Test func theOutputEndsWhenTheChildDiesWhileThePipeIsStillOpen() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        var (running, reader, pid) = try started(fixture, [])
        kill(pid, SIGKILL)
        reader.read(until: { _ in false })
        #expect(reader.reachedEnd)
        try running.closeInput()
        running.process.waitUntilExit()
    }

    @Test func killingTheParentWithSigkillEndsTheChild() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        // A parent of its own, holding the only writing end, as the app does.
        let parent = """
            my $wrapper = shift @ARGV;
            open(my $pipe, '|-', '/bin/sh', '-c', $wrapper, 'sh', @ARGV) or die;
            sleep 60;
            """
        let running = try Running(AdapterCommand(
            executable: "/usr/bin/perl",
            arguments: ["-e", parent, ShellWrapper.script, "/usr/bin/perl", fixture.script]))
        var reader = running.reader
        reader.read(until: { !$0.lines.isEmpty })
        let pid = try #require(reader.lines.first.flatMap { pid_t($0) })
        kill(running.process.processIdentifier, SIGKILL)
        reader.read(until: { _ in false })
        #expect(reader.reachedEnd)
        #expect(isGone(pid))
        running.process.waitUntilExit()
    }
}
