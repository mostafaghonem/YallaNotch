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
        if row.isGone { return text("state.ended") }
        return switch row.session.state {
        case .working: text("state.working")
        case .waiting: text("state.waiting")
        case .idle: text("state.idle")
        case nil: nil
        }
    }

    func unreadableText(_ tool: AgentTool) -> String {
        text("unreadable", text("tool.\(tool.rawValue)"))
    }
}
