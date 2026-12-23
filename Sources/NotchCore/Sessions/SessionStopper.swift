import Darwin
import Foundation

public enum SessionStopResult: Equatable, Sendable {
    /// Asked to end. It is gone only once the list says so.
    case requested
    case alreadyGone
    /// It is not as the owner saw it, so nothing was stopped.
    case changed
    case failed
}

public protocol SessionStopping: Sendable {
    func stop(_ session: AgentSession) async -> SessionStopResult
}

/// Ends one session that the owner chose. The one place where the app ends someone's work.
public actor SessionStopper: SessionStopping {
    private let home: URL
    private let claude: any ClaudeStopListing
    private let processes: any ProcessLooking
    private let user: uid_t
    /// This app and what started it.
    private let ownProcesses: Set<Int32>
    private let limit: Duration
    private let now: @Sendable () -> Date
    private var underWay: [String: Task<SessionStopResult, Never>] = [:]

    public init(
        home: URL, claude: any ClaudeStopListing, processes: any ProcessLooking = SystemProcesses(),
        user: uid_t = getuid(),
        ownProcesses: Set<Int32> = Set(ProcessAncestry.chain(from: getpid(), parent: ProcessAncestry.parent(of:))),
        limit: Duration = .seconds(10), now: @escaping @Sendable () -> Date
    ) {
        self.home = home
        self.claude = claude
        self.processes = processes
        self.user = user
        self.ownProcesses = ownProcesses
        self.limit = limit
        self.now = now
    }

    /// `session` is the row as the owner saw it. A second call while one is under way for the same
    /// session starts nothing, and has the first one's result.
    public func stop(_ session: AgentSession) async -> SessionStopResult {
        if let first = underWay[session.id] { return await first.value }
        let clickedAt = now()
        // Stored before anything is awaited, and not tied to the caller: closing the tab does not
        // cut a stop in half.
        let task = Task { await self.perform(session, clickedAt: clickedAt) }
        underWay[session.id] = task
        let result = await task.value
        underWay[session.id] = nil
        return result
    }

    private func perform(_ session: AgentSession, clickedAt: Date) async -> SessionStopResult {
        guard session.tool == .claude, let seen = session.stop else { return .failed }
        let (answer, program) = await claude.listing()
        // A list that cannot be read says nothing about the session, so nothing is stopped.
        guard case .agents(let agents) = answer else { return .failed }
        let same = agents.filter { "\(AgentTool.claude.rawValue):\($0.id)" == session.id }
        guard !same.isEmpty else { return .alreadyGone }
        guard same.contains(where: { $0.stop == seen }) else { return .changed }
        switch seen {
        case .background(let id):
            guard let program else { return .failed }
            return await run(program, stopping: id)
        case .process(let pid):
            return end(pid, clickedAt: clickedAt)
        }
    }

    /// Checked and signalled without a suspension between, so nothing can come in between here.
    private func end(_ pid: Int32, clickedAt: Date) -> SessionStopResult {
        guard pid > 1, !ownProcesses.contains(pid) else { return .failed }
        guard let facts = processes.facts(of: pid) else { return .alreadyGone }
        // A process that started after the click has only taken over the number.
        guard facts.user == user, facts.startedAt < clickedAt,
            ClaudeCodeProcess.matches(executable: facts.executable, arguments: facts.arguments)
        else { return .changed }
        return switch processes.askToEnd(pid) {
        case 0: .requested
        case ESRCH: .alreadyGone
        default: .failed
        }
    }

    /// `claude stop`, outside the sandbox the list is read in: that one refuses every write and
    /// every connection, and stopping needs both. The arguments are an array: no shell reads them.
    private func run(_ program: URL, stopping id: String) async -> SessionStopResult {
        let process = Process()
        process.executableURL = program
        process.arguments = ["stop", id]
        // Also the temporary folder: the command has to find the tool's supervisor, whose socket may be there.
        process.environment = ClaudeCommand.environment(for: program, home: home)
            .merging(["TMPDIR": NSTemporaryDirectory()]) { _, own in own }
        process.currentDirectoryURL = URL(filePath: "/")
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let (exits, exited) = AsyncStream<Int32>.makeStream()
        process.terminationHandler = { @Sendable ended in
            exited.yield(ended.terminationReason == .exit ? ended.terminationStatus : -1)
            exited.finish()
        }
        do { try process.run() } catch { return .failed }
        let deadline = Task { [limit] in
            try? await Task.sleep(for: limit)
            if !Task.isCancelled { exited.finish() }
        }
        defer { deadline.cancel() }
        for await status in exits {
            return status == 0 ? .requested : .failed
        }
        // Too slow. This is the command that was started here, not a session.
        process.terminate()
        return .failed
    }
}
