import NotchCore

/// Every module, in the order of the tabs and of the cards on Home.
enum ModuleRegistry {
    static func makeModules(context: ModuleContext) -> [any NotchModule] {
        let features: [any NotchModule] = [
            MusicModule(context: pinningSeparately(context)),
            TimerModule(context: pinningSeparately(context)),
            CalendarModule(context: pinningSeparately(context)),
            TasksModule(context: pinningSeparately(context)),
            PrayerModule(context: pinningSeparately(context)),
            TrayModule(context: pinningSeparately(context)),
            CameraModule(context: pinningSeparately(context)),
            BatteryModule(context: pinningSeparately(context)),
            SessionsModule(context: pinningSeparately(context)),
            LinksModule(context: pinningSeparately(context), clipboard: SharedClipboard(settings: context.settings)),
        ]
        return [HomeModule(context: context, features: features)] + features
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
            })
    }
}
