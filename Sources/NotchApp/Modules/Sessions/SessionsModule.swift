import AppKit
import NotchCore
import Observation
import SwiftUI

/// The running AI sessions. It reads them while its tab is on screen and at no other time, and
/// keeps nothing once the tab is closed.
@Observable
final class SessionsModule: NotchModule {
    let id = ModuleID.sessions
    let tab: ModuleTab? = ModuleTab(symbol: "terminal", titleKey: "tab.title", table: "Sessions", tint: .blue)

    /// False until the first answer: saying there are no sessions would be untrue.
    private(set) var isLoaded = false
    private(set) var rows: [SessionRow] = []
    private(set) var unreadable: [AgentTool] = []
    /// The app each row's click brings forward, by row id. A row without one is not a button.
    private(set) var apps: [String: URL] = [:]

    @ObservationIgnored let context: ModuleContext
    /// A new one for each visit, so that what it remembers ends with the visit.
    @ObservationIgnored private let makeReader: () -> any SessionReader
    @ObservationIgnored private let appURL: (AgentSession) -> URL?
    @ObservationIgnored private let open: (URL) -> Void
    @ObservationIgnored private var latest = SessionScan(sessions: [], unreadable: [])
    /// The pointer is over the list, so its rows stay where they are.
    @ObservationIgnored private var isHeld = false
    @ObservationIgnored private var isVisible = false
    /// Kept when cancelled, so that the next visit starts only after it has ended.
    @ObservationIgnored private var reading: Task<Void, Never>?

    init(
        context: ModuleContext,
        makeReader: @escaping () -> any SessionReader = { SessionsModule.diskReader() },
        appURL: @escaping (AgentSession) -> URL? = { SessionsModule.runningApp(of: $0) },
        open: @escaping (URL) -> Void = { SessionsModule.bringForward($0) }
    ) {
        self.context = context
        self.makeReader = makeReader
        self.appURL = appURL
        self.open = open
    }

    func makeTabView() -> AnyView {
        AnyView(SessionsTabView(module: self))
    }

    func tabVisibilityChanged(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible
        if visible { startReading() } else { forget() }
    }

    func stop() {
        isVisible = false
        forget()
    }

    func hold(_ held: Bool) {
        guard held != isHeld else { return }
        isHeld = held
        if !held, isLoaded { show(latest) }
    }

    /// Takes these sessions as what is running. The reader's answers arrive here, and fixtures.
    func show(_ scan: SessionScan) {
        latest = scan
        let merged = SessionList.merge(
            shown: rows, fresh: scan.sessions, isHeld: isHeld, unreadable: scan.unreadable)
        let found = Dictionary(
            merged.filter { !$0.isGone }.compactMap { row in appURL(row.session).map { (row.id, $0) } },
            uniquingKeysWith: { first, _ in first })
        // Only what changed is set, so that an unchanged answer redraws nothing.
        if rows != merged { rows = merged }
        if apps != found { apps = found }
        // The notice sits above the rows, so it waits too: it would push them from under the pointer.
        if !isHeld || rows.isEmpty, unreadable != scan.unreadable { unreadable = scan.unreadable }
        if !isLoaded { isLoaded = true }
    }

    func activate(_ session: AgentSession) {
        // Asked again: the app may have quit since the row was drawn.
        if let app = appURL(session) { open(app) }
    }

    private func startReading() {
        let previous = reading
        reading = Task { [weak self, makeReader] in
            // Never two reads at a time, however quickly the tab is closed and opened.
            await previous?.value
            guard !Task.isCancelled else { return }
            let reader = makeReader()
            while !Task.isCancelled {
                let scan = await reader.read(now: Date())
                guard !Task.isCancelled, let self else { return }
                show(scan)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Cancelling stops a command that still runs, at once.
    private func forget() {
        reading?.cancel()
        isLoaded = false
        isHeld = false
        latest = SessionScan(sessions: [], unreadable: [])
        rows = []
        unreadable = []
        apps = [:]
    }

    static func diskReader() -> any SessionReader {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return SessionScanner(home: home, claude: ClaudeCommand(home: home))
    }

    /// For Claude Code, the first app above its process. For Codex, its own app.
    static func runningApp(of session: AgentSession) -> URL? {
        switch session.tool {
        case .codex:
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex").first?.bundleURL
        case .claude:
            session.pid.flatMap { pid in
                ProcessAncestry.chain(from: pid, parent: ProcessAncestry.parent(of:)).lazy
                    .compactMap { NSRunningApplication(processIdentifier: $0) }
                    .first { $0.activationPolicy == .regular }?
                    .bundleURL
            }
        }
    }

    /// Opening an app that runs brings it forward, also from a panel that is not the key window.
    static func bringForward(_ app: URL) {
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
