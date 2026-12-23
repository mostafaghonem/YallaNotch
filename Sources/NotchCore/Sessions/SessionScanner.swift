import Foundation

/// Reads the sessions of both tools from a home folder. Everything it remembers goes with it.
public actor SessionScanner: SessionReader {
    /// A Codex session is listed while its file has changed this recently.
    private static let codexRecent: TimeInterval = 12 * 3600
    /// Bad answers in a row before rows that were read are given up.
    private static let patience = 3

    private let home: URL
    private let claude: any ClaudeListing
    private var lastAgents: [ClaudeAgent]?
    private var failures = 0
    private var claudeTails = TailMemory<ClaudeTranscript.Latest>()
    private var codexTails = TailMemory<CodexFormats.Latest>()
    private var codexMetas: [URL: CodexMeta] = [:]

    public init(home: URL, claude: any ClaudeListing) {
        self.home = home
        self.claude = claude
    }

    public func read(now: Date) async -> SessionScan {
        let answer = await claude.agents()
        // Nobody waits for the rest.
        guard !Task.isCancelled else { return SessionScan(sessions: [], unreadable: []) }
        var unreadable: [AgentTool] = []
        var agents: [ClaudeAgent] = []
        switch answer {
        case .notInstalled:
            lastAgents = nil
        case .agents(let found):
            failures = 0
            lastAgents = found
            agents = found
        case .unreadable:
            failures += 1
            if let lastAgents, failures < Self.patience {
                agents = lastAgents
            } else {
                lastAgents = nil
                unreadable.append(.claude)
            }
        }
        var sessions = claudeSessions(agents)
        if let codex = codexSessions(now: now) {
            sessions += codex
        } else {
            unreadable.append(.codex)
        }
        return SessionScan(sessions: SessionList.sorted(sessions), unreadable: unreadable)
    }

    private func claudeSessions(_ agents: [ClaudeAgent]) -> [AgentSession] {
        guard !agents.isEmpty else { return [] }
        let projects = home.appending(path: ".claude/projects")
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: projects.path(percentEncoded: false))) ?? []
        return agents.map { agent in
            let transcript = transcript(of: agent.id, in: folders.map { projects.appending(path: $0) })
            var step: SessionStep?
            if agent.state == .working, let transcript {
                let latest = claudeTails.finding(
                    at: transcript.url, parse: ClaudeTranscript.latest, combine: { $0 ?? $1 })
                if case .step(let found) = latest { step = found }
            }
            return AgentSession(
                id: "\(AgentTool.claude.rawValue):\(agent.id)", tool: .claude, title: agent.title,
                folder: agent.folder, state: agent.state, step: step,
                changedAt: transcript?.changed ?? agent.startedAt ?? .distantPast, pid: agent.pid, stop: agent.stop)
        }
    }

    /// Its log: `<id>.jsonl` in one of the project folders, the newest if it was moved.
    private func transcript(of id: String, in folders: [URL]) -> (url: URL, changed: Date)? {
        // The id becomes part of a path.
        guard id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else {
            return nil
        }
        return folders
            .compactMap { folder in
                let url = folder.appending(path: "\(id).jsonl", directoryHint: .notDirectory)
                return SessionFiles.stamp(of: url).map { (url: url, changed: $0.changed) }
            }
            .max { $0.changed < $1.changed }
    }

    /// Nil when Codex is there and cannot be read.
    private func codexSessions(now: Date) -> [AgentSession]? {
        let root = home.appending(path: ".codex/sessions")
        guard FileManager.default.fileExists(atPath: root.path(percentEncoded: false)) else { return [] }
        guard let recent = rollouts(under: root, changedAfter: now.addingTimeInterval(-Self.codexRecent)) else {
            return nil
        }
        guard !recent.isEmpty else { return [] }
        let index = try? Data(contentsOf: home.appending(path: ".codex/session_index.jsonl"))
        let titles = CodexFormats.titles(index ?? Data())
        var sessions: [AgentSession] = []
        var readable = 0
        var broken = 0
        for file in recent {
            var meta = codexMetas[file.url]
            if meta == nil {
                switch SessionFiles.firstLine(of: file.url) {
                case .line(let line):
                    meta = CodexFormats.meta(line)
                    if meta == nil { broken += 1 }
                case .unfinished: break
                case .unreadable: broken += 1
                }
                codexMetas[file.url] = meta
            }
            guard let meta else { continue }
            readable += 1
            guard !meta.isSubagent else { continue }
            let latest = codexTails.finding(at: file.url, parse: CodexFormats.latest) { new, old in
                guard let new else { return old }
                guard new.isRunning == nil else { return new }
                return CodexFormats.Latest(isRunning: old?.isRunning, step: new.step)
            }
            let state = CodexFormats.state(isRunning: latest?.isRunning, changed: file.changed, now: now)
            sessions.append(AgentSession(
                id: "\(AgentTool.codex.rawValue):\(meta.id)", tool: .codex, title: titles[meta.id],
                folder: meta.folder, state: state, step: state == .working ? latest?.step : nil,
                changedAt: file.changed, pid: nil))
        }
        return readable == 0 && broken > 0 ? nil : sessions
    }

    /// Every rollout file that changed lately, wherever its day's folder is: a resumed session
    /// stays where it started. Older ones are compressed and are not rollouts by their name.
    private func rollouts(under root: URL, changedAfter limit: Date) -> [(url: URL, changed: Date)]? {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        var failed = false
        let files = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles],
            errorHandler: { url, _ in
                if url.lastPathComponent == root.lastPathComponent { failed = true }
                return true
            })
        var recent: [(url: URL, changed: Date)] = []
        while let url = files?.nextObject() as? URL {
            guard url.pathExtension == "jsonl",
                let changed = try? url.resourceValues(forKeys: Set(keys)).contentModificationDate, changed >= limit
            else { continue }
            recent.append((url, changed))
        }
        return failed || files == nil ? nil : recent
    }
}
