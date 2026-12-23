import AppKit
import NotchCore
import Observation
import SwiftUI

/// The two answers to "Stop this session?".
enum StopChoice {
    case keep, stop
}

/// The running AI sessions. It reads them while its tab is on screen and at no other time, and
/// keeps nothing once the tab is closed.
@Observable
final class SessionsModule: NotchModule {
    let id = ModuleID.sessions
    let tab: ModuleTab? = ModuleTab(symbol: "terminal", titleKey: "tab.title", table: "Sessions", tint: .blue)

    /// The rows and what they say about stopping.
    private(set) var board = SessionBoard()
    var rows: [SessionRow] { board.rows }
    var unreadable: [AgentTool] { board.unreadable }
    /// False until the first answer: saying there are no sessions would be untrue.
    var isLoaded: Bool { board.isLoaded }
    /// Which of the two answers Return and the focus ring are on. Keep, each time a question opens.
    private(set) var choice = StopChoice.keep
    /// The row under the pointer, which shows its stop button.
    private(set) var hovered: String?
    /// The app each row's click brings forward, by row id. A row without one is not a button.
    private(set) var apps: [String: URL] = [:]

    @ObservationIgnored let context: ModuleContext
    /// One for the module's whole life, so that a session is never stopped twice at once.
    @ObservationIgnored private let stopper: any SessionStopping
    @ObservationIgnored private let now: () -> Date
    /// A new one for each visit, so that what it remembers ends with the visit.
    @ObservationIgnored private let makeReader: () -> any SessionReader
    @ObservationIgnored private let appURL: (AgentSession) -> URL?
    @ObservationIgnored private let open: (URL) -> Void
    /// Takes the keys while a question is open: see `StopKeys`.
    @ObservationIgnored weak var keyView: NSView?
    @ObservationIgnored private var asked: String?
    @ObservationIgnored private var isPinned = false
    @ObservationIgnored private let wakeUp = DeadlineTask()
    @ObservationIgnored private var isVisible = false
    /// Kept when cancelled, so that the next visit starts only after it has ended.
    @ObservationIgnored private var reading: Task<Void, Never>?

    /// `makeReader` and `stopper` are nil in the app: it then reads and stops with one `claude`
    /// command, so that its listings never overlap.
    init(
        context: ModuleContext,
        makeReader: (() -> any SessionReader)? = nil,
        stopper: (any SessionStopping)? = nil,
        now: @escaping () -> Date = { Date() },
        appURL: @escaping (AgentSession) -> URL? = { SessionsModule.runningApp(of: $0) },
        open: @escaping (URL) -> Void = { SessionsModule.bringForward($0) }
    ) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let claude = ClaudeCommand(home: home)
        self.context = context
        self.makeReader = makeReader ?? { SessionScanner(home: home, claude: claude) }
        self.stopper = stopper ?? SessionStopper(home: home, claude: claude, now: { Date() })
        self.now = now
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
        change { $0.hold(held, now: now()) }
    }

    func hover(_ id: String, _ isOver: Bool) {
        if isOver {
            hovered = id
        } else if hovered == id {
            hovered = nil
        }
    }

    /// Takes these sessions as what is running. The reader's answers arrive here, and fixtures.
    func show(_ scan: SessionScan) {
        change { $0.show(scan, now: now()) }
    }

    func activate(_ session: AgentSession) {
        // Never while its question is open.
        guard board.stops.question?.session.id != session.id else { return }
        // Asked again: the app may have quit since the row was drawn.
        if let app = appURL(session) { open(app) }
    }

    // MARK: - Stopping

    /// Opens the question on a row. Nothing is stopped by this.
    func ask(_ id: String) {
        change { $0.ask(id, now: now()) }
    }

    func toggleChoice() {
        choice = choice == .keep ? .stop : .keep
    }

    /// The only way a session is stopped: Stop, chosen under its open question.
    func answer(_ answer: StopChoice, byEscape: Bool = false) {
        switch answer {
        case .keep:
            change(byEscape: byEscape) { $0.keep(now: now()) }
        case .stop:
            var confirmed: AgentSession?
            change { confirmed = $0.confirm(now: now()) }
            guard let session = confirmed else { return }
            Task { [weak self, stopper] in
                let result = await stopper.stop(session)
                guard let self else { return }
                change { $0.finished(session.id, result, now: self.now()) }
            }
        }
    }

    /// Every change to the board goes through here, so that the keyboard and the pin follow the
    /// question however it opens or closes.
    func change(byEscape: Bool = false, _ edit: (inout SessionBoard) -> Void) {
        var next = board
        edit(&next)
        let found = Dictionary(
            next.rows.filter { !$0.isGone }.compactMap { row in appURL(row.session).map { (row.id, $0) } },
            uniquingKeysWith: { first, _ in first })
        // Only what changed is set, so that an unchanged answer redraws nothing.
        if board != next { board = next }
        if apps != found { apps = found }

        let question = board.stops.question?.session.id
        if question != asked {
            asked = question
            choice = .keep
            pin(question != nil)
            if question != nil { takeKeyboard() } else { giveKeyboardBack(byEscape: byEscape) }
        }
        // By the time left, so that a fixed clock does not make it fire again and again.
        wakeUp.schedule(board.stops.deadline.map { Date().addingTimeInterval($0.timeIntervalSince(now())) }) {
            [weak self] in
            guard let self else { return }
            change { $0.tick(now: self.now()) }
        }
    }

    private func pin(_ pinned: Bool) {
        guard pinned != isPinned else { return }
        isPinned = pinned
        context.setPinned(pinned)
    }

    /// The panel is usually not key, and Escape and Return have to reach the question.
    private func takeKeyboard() {
        guard let view = keyView, let panel = view.window as? NotchPanel, panel.allowsKey else { return }
        panel.makeKey()
        _ = panel.makeFirstResponder(view)
    }

    /// After Escape the panel keeps the keyboard, so that the next Escape closes it, as after a
    /// text field. Otherwise it goes back to the app the user is in.
    private func giveKeyboardBack(byEscape: Bool) {
        guard let panel = keyView?.window as? NotchPanel, panel.firstResponder === keyView else { return }
        if byEscape { panel.cancelEditing() } else { panel.releaseKeyboard() }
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

    /// Cancelling stops a command that still runs, at once. A stop that was confirmed goes on.
    private func forget() {
        reading?.cancel()
        hovered = nil
        change { $0 = SessionBoard() }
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
