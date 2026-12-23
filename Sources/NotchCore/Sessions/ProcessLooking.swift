import Darwin
import Foundation

/// What is known of one process, to tell whether it is the session it is said to be.
public struct ProcessFacts: Equatable, Sendable {
    public let user: uid_t
    public let startedAt: Date
    /// The file it runs, or the path it was started by when that file is gone. Empty if unknown.
    public let executable: String
    public let arguments: [String]

    public init(user: uid_t, startedAt: Date, executable: String, arguments: [String]) {
        self.user = user
        self.startedAt = startedAt
        self.executable = executable
        self.arguments = arguments
    }
}

/// The only way this app looks at a process or signals one.
public protocol ProcessLooking: Sendable {
    /// Nil for a process that is not there, or that has ended and only waits to be collected.
    func facts(of pid: Int32) -> ProcessFacts?
    /// The ordinary request to end, to this one process. Returns 0, or the system's error number.
    func askToEnd(_ pid: Int32) -> Int32
}

public struct SystemProcesses: ProcessLooking {
    private let send: @Sendable (pid_t, Int32) -> Int32

    public init() {
        self.init { kill($0, $1) == 0 ? 0 : errno }
    }

    /// Tests pass a recorder here, so that the guard below is tried without a real signal.
    init(send: @escaping @Sendable (pid_t, Int32) -> Int32) {
        self.send = send
    }

    public func facts(of pid: Int32) -> ProcessFacts? {
        guard pid > 0 else { return nil }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, u_int(query.count), &info, &size, nil, 0) == 0, size > 0, info.kp_proc.p_pid == pid,
            Int32(info.kp_proc.p_stat) != SZOMB
        else { return nil }
        let started = info.kp_proc.p_un.__p_starttime
        let (launched, arguments) = Self.launch(of: pid)
        return ProcessFacts(
            user: info.kp_eproc.e_ucred.cr_uid,
            startedAt: Date(timeIntervalSince1970: Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000),
            executable: Self.path(of: pid) ?? launched, arguments: arguments)
    }

    /// Never a group: `kill` takes 0 and below to mean many processes.
    public func askToEnd(_ pid: Int32) -> Int32 {
        guard pid > 1 else { return EINVAL }
        return send(pid, SIGTERM)
    }

    /// Nil when the file was removed, as an update does with an old version.
    private static func path(of pid: Int32) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }

    private static func launch(of pid: Int32) -> (path: String, arguments: [String]) {
        var query = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&query, u_int(query.count), nil, &size, nil, 0) == 0, size > 0 else { return ("", []) }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, u_int(query.count), &bytes, &size, nil, 0) == 0 else { return ("", []) }
        return parse(procargs: Array(bytes.prefix(size)))
    }

    /// `KERN_PROCARGS2`: the number of arguments, the path, zeros, then the arguments, each ended
    /// by a zero. The environment follows and is never read.
    static func parse(procargs bytes: [UInt8]) -> (path: String, arguments: [String]) {
        guard bytes.count > 4 else { return ("", []) }
        let count = bytes.prefix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        var rest = bytes.dropFirst(4)
        func next() -> String? {
            guard let end = rest.firstIndex(of: 0) else { return nil }
            defer { rest = rest[(end + 1)...] }
            return String(decoding: rest[rest.startIndex..<end], as: UTF8.self)
        }
        guard let path = next() else { return ("", []) }
        rest = rest.drop { $0 == 0 }
        var arguments: [String] = []
        while arguments.count < count, let argument = next() { arguments.append(argument) }
        return (path, arguments)
    }
}

/// Whether a process is Claude Code, by what it runs. In doubt it is not.
public enum ClaudeCodeProcess {
    /// The installer keeps each version as a file named by its number, in `claude/versions`.
    /// Otherwise the file, or the name it was started by, is exactly `claude`: the desktop app's
    /// own `Claude` is not. A `node` or `bun` counts when the script it runs is one of these.
    public static func matches(executable: String, arguments: [String]) -> Bool {
        if isClaude(executable) { return true }
        let name = (executable as NSString).lastPathComponent
        if name == "node" || name == "bun" {
            if let first = arguments.first, isClaude(first) { return true }
            guard let script = script(in: arguments) else { return false }
            return isClaude(script)
        }
        return arguments.first.map(isClaude) ?? false
    }

    private static func isClaude(_ path: String) -> Bool {
        let parts = (path as NSString).pathComponents
        guard let name = parts.last else { return false }
        if name == "claude" { return true }
        return parts.count >= 3 && parts.suffix(3).prefix(2) == ["claude", "versions"]
            && name.first?.isNumber == true && name.allSatisfy { $0.isNumber || $0 == "." }
    }

    /// The first argument that is not an option. Only options that take no value of their own may
    /// come before it: after any other one the next argument could be its value.
    private static func script(in arguments: [String]) -> String? {
        for argument in arguments.dropFirst() {
            guard argument.hasPrefix("-") else { return argument }
            let alone = argument.hasPrefix("--")
                && (argument.contains("=") || argument.hasPrefix("--no-") || argument.hasPrefix("--enable-"))
            guard alone else { return nil }
        }
        return nil
    }
}
