import Foundation

/// The transport commands, numbered as the system numbers them.
public enum MediaCommand: Int, Sendable {
    case play = 0
    case pause = 1
    case togglePlayPause = 2
    case next = 4
    case previous = 5
}

/// A program and its arguments.
public struct AdapterCommand: Equatable, Sendable {
    public let executable: String
    public let arguments: [String]

    public init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }
}

/// The command lines of mediaremote-adapter, which only answers to `/usr/bin/perl`.
public struct AdapterCommands: Equatable, Sendable {
    private static let perl = "/usr/bin/perl"
    public let script: String
    public let framework: String

    public init(script: String, framework: String) {
        self.script = script
        self.framework = framework
    }

    /// Long-running, one JSON object per line. Its standard input must be a pipe that only the
    /// app holds: see `ShellWrapper`.
    public var stream: AdapterCommand {
        ShellWrapper.command(running: [Self.perl, script, framework, "stream", "--micros"])
    }

    public func send(_ command: MediaCommand) -> AdapterCommand {
        oneShot(["send", String(command.rawValue)])
    }

    public func seek(to position: TimeInterval) -> AdapterCommand {
        let micros = position.isFinite ? max(0, (position * 1_000_000).rounded()) : 0
        return oneShot(["seek", String(Int64(micros))])
    }

    private func oneShot(_ arguments: [String]) -> AdapterCommand {
        AdapterCommand(executable: Self.perl, arguments: [script, framework] + arguments)
    }
}
