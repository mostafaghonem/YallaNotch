import Foundation

public enum ClaudeListingAnswer: Equatable, Sendable {
    case notInstalled
    case unreadable
    case agents([ClaudeAgent])
}

public protocol ClaudeListing: Sendable {
    func agents() async -> ClaudeListingAnswer
}

/// The places `claude` is looked for. An app opened from Finder has a bare `PATH`, and a login
/// shell is not started.
public enum ClaudeLocator {
    /// The places `claude` is looked for, the newest installed one first.
    public static func candidates(home: URL) -> [URL] {
        let nvm = home.appending(path: ".nvm/versions/node")
        let versions = (try? FileManager.default.contentsOfDirectory(atPath: nvm.path(percentEncoded: false))) ?? []
        let newest = versions
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { nvm.appending(path: $0).appending(path: "bin/claude") }
            .first { isProgram($0) }
        return newestFirst([
            home.appending(path: ".local/bin/claude"), URL(filePath: "/opt/homebrew/bin/claude"),
            URL(filePath: "/usr/local/bin/claude"), home.appending(path: ".claude/local/claude"),
        ] + (newest.map { [$0] } ?? []))
    }

    /// The programs that can run, the newest first by the file each one resolves to. A tie keeps the input order.
    static func newestFirst(_ programs: [URL]) -> [URL] {
        programs.enumerated()
            .filter { isProgram($0.element) }
            .map { (url: $0.element, index: $0.offset, changed: modified($0.element)) }
            .sorted { $0.changed != $1.changed ? $0.changed > $1.changed : $0.index < $1.index }
            .map(\.url)
    }

    static func isProgram(_ url: URL) -> Bool {
        FileManager.default.isExecutableFile(atPath: url.path(percentEncoded: false))
    }

    private static func modified(_ url: URL) -> Date {
        let target = url.resolvingSymlinksInPath().path(percentEncoded: false)
        let attributes = try? FileManager.default.attributesOfItem(atPath: target)
        return attributes?[.modificationDate] as? Date ?? .distantPast
    }
}

/// The list, and the program that gave it, which is the one to stop its sessions with.
public protocol ClaudeStopListing: Sendable {
    func listing() async -> (answer: ClaudeListingAnswer, program: URL?)
}

/// `claude agents --json`, the tool's own list of its sessions.
public actor ClaudeCommand: ClaudeListing, ClaudeStopListing {
    /// The system refuses the command every write outside `/dev` and every connection to the
    /// network, so asking it changes nothing: no file, no token, no update. It answers the same.
    static let sandbox = """
        (version 1)
        (allow default)
        (deny file-write*)
        (allow file-write* (subpath "/dev"))
        (deny network-outbound (remote ip))
        (deny network-inbound (local ip))
        """

    private let home: URL
    private let fixedCandidates: [URL]?
    private let limit: Duration
    /// The one that last answered, or the one to try next.
    private var choice: URL?
    private var hasAnswered = false
    private var failures = 0
    private var isListing = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    public init(home: URL, candidates: [URL]? = nil, limit: Duration = .seconds(3)) {
        self.home = home
        fixedCandidates = candidates
        self.limit = limit
    }

    public func agents() async -> ClaudeListingAnswer {
        await listing().answer
    }

    /// Never two at a time: one asked for while another runs waits for it, and then runs itself,
    /// so that a stop reads a list no older than the click. Cancelling the caller still stops the
    /// command, as the wait is in the caller's own task.
    public func listing() async -> (answer: ClaudeListingAnswer, program: URL?) {
        while isListing {
            await withCheckedContinuation { waiting.append($0) }
        }
        isListing = true
        defer {
            isListing = false
            waiting.forEach { $0.resume() }
            waiting = []
        }
        return await ask()
    }

    private func ask() async -> (answer: ClaudeListingAnswer, program: URL?) {
        let found = (fixedCandidates ?? ClaudeLocator.candidates(home: home)).filter(ClaudeLocator.isProgram)
        guard let first = found.first else {
            // Sessions without the program: it is installed somewhere that is not looked in.
            let projects = home.appending(path: ".claude/projects").path(percentEncoded: false)
            return (FileManager.default.fileExists(atPath: projects) ? .unreadable : .notInstalled, nil)
        }
        let program = choice.flatMap { found.contains($0) ? $0 : nil } ?? first
        choice = program
        let output = await TimedCommand.run(
            ["/usr/bin/sandbox-exec", "-p", Self.sandbox, program.path(percentEncoded: false), "agents", "--json"],
            environment: Self.environment(for: program, home: home), limit: limit)
        // Also when stopped: a whole array is an answer, even if something it started holds on.
        if let agents = ClaudeAgents.parse(output.data) {
            hasAnswered = true
            failures = 0
            return (.agents(agents), program)
        }
        guard !Task.isCancelled else { return (.unreadable, nil) }
        failures += 1
        // One failure can be an update in progress. A program that never worked gets no second try.
        if !hasAnswered || failures > 1, let index = found.firstIndex(of: program) {
            choice = found[(index + 1) % found.count]
            hasAnswered = false
        }
        return (.unreadable, nil)
    }

    /// Only what it needs. Its own folder is on the path for an install that runs on `node`.
    static func environment(for program: URL, home: URL) -> [String: String] {
        var home = home.path(percentEncoded: false)
        if home.count > 1 && home.hasSuffix("/") { home.removeLast() }
        let folder = program.deletingLastPathComponent().path(percentEncoded: false)
        return [
            "HOME": home, "USER": NSUserName(), "LOGNAME": NSUserName(),
            "PATH": "\(folder):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin",
            "DISABLE_AUTOUPDATER": "1", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
        ]
    }
}
