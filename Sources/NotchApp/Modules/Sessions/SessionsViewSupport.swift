import NotchCore

extension SessionsModule {
    func text(_ key: String, _ args: CVarArg...) -> String {
        // The strings here take at most two arguments.
        switch args.count {
        case 0: context.l10n(key, table: "Sessions")
        case 1: context.l10n(key, table: "Sessions", args[0])
        default: context.l10n(key, table: "Sessions", args[0], args[1])
        }
    }

    func text(for step: SessionStep) -> String {
        switch step {
        case .described(let description): description
        case .reading: text("step.reading")
        case .editing: text("step.editing")
        case .searching: text("step.searching")
        case .running: text("step.running")
        case .usingTool: text("step.tool")
        }
    }

    /// Nil when the state is not known.
    func stateText(_ row: SessionRow) -> String? {
        let note = board.stops.notes[row.id]
        if case .stopping = note { return text("note.stopping") }
        if case .ended = note { return text("state.ended") }
        if row.isGone { return text("state.ended") }
        return switch row.session.state {
        case .working: text("state.working")
        case .waiting: text("state.waiting")
        case .idle: text("state.idle")
        case nil: nil
        }
    }

    /// What became of an attempt to stop, in the place of what the session is doing.
    func noteText(_ id: String) -> String? {
        switch board.stops.notes[id] {
        case .stillRunning: text("note.stillRunning")
        case .failed: text("note.failed")
        case .changed: text("note.changed")
        case .stopping, .ended, nil: nil
        }
    }

    /// What happens on Stop, and how to go on with the conversation afterwards.
    func consequenceText(_ session: AgentSession, isWorking: Bool) -> String {
        // The command is left to right in either language.
        let command = switch session.stop {
        case .background(let id): "claude attach \(id)"
        case .process, nil: "claude --resume"
        }
        let consequence = text("stop.consequence", "\u{2066}\(command)\u{2069}")
        guard isWorking else { return consequence }
        let working = text("stop.working")
        return "\(working) \(consequence)"
    }

    func unreadableText(_ tool: AgentTool) -> String {
        text("unreadable", text("tool.\(tool.rawValue)"))
    }
}
