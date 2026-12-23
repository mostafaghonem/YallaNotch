import NotchCore

/// Every module, in the order of the tabs. Home puts its cards in an order of its own.
enum ModuleRegistry {
    /// The features this build has: one line here installs one.
    private static let features: [(id: ModuleID, make: (ModuleContext) -> any NotchModule)] = [
        (.music, { MusicModule(context: $0) }),
        (.timer, { TimerModule(context: $0) }),
        (.calendar, { CalendarModule(context: $0) }),
        (.tasks, { TasksModule(context: $0) }),
        (.prayer, { PrayerModule(context: $0) }),
        (.tray, { TrayModule(context: $0) }),
        (.clipboard, { ClipboardModule(context: $0, clipboard: sharedClipboard($0)) }),
        (.notes, { NotesModule(context: $0) }),
        (.camera, { CameraModule(context: $0) }),
        (.sessions, { SessionsModule(context: $0) }),
        (.quickSettings, { QuickSettingsModule(context: $0) }),
        (.battery, { BatteryModule(context: $0) }),
        (.links, { LinksModule(context: $0, clipboard: sharedClipboard($0)) }),
    ]

    /// Held by the modules that use it, so that they get the same one.
    private static weak var clipboard: SharedClipboard?

    private static func sharedClipboard(_ context: ModuleContext) -> SharedClipboard {
        if let clipboard { return clipboard }
        let new = SharedClipboard(settings: context.settings)
        clipboard = new
        return new
    }

    /// What is installed, for those who offer a choice per feature without building any.
    static var installed: Set<ModuleID> {
        Set(features.map(\.id))
    }

    static func makeModules(context: ModuleContext) -> [any NotchModule] {
        let modules = features.map { $0.make(pinningSeparately(context)) }
        return [HomeModule(context: context, features: modules)] + modules
    }

    /// The host counts pins, so a module must only pass on its own changes: then one module's
    /// unpin cannot undo another's pin.
    private static func pinningSeparately(_ context: ModuleContext) -> ModuleContext {
        var isPinned = false
        return ModuleContext(
            settings: context.settings, l10n: context.l10n, postAlert: context.postAlert,
            retractAlert: context.retractAlert, openTab: context.openTab,
            setPinned: { pinned in
                guard pinned != isPinned else { return }
                isPinned = pinned
                context.setPinned(pinned)
            },
            closePanel: context.closePanel, updateAlert: context.updateAlert)
    }
}
