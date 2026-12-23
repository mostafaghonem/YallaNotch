import AppKit
import NotchCore
import Observation
import SwiftUI

/// The quick settings tab, and the sign in the header while Don't Sleep is on. `QuickSettingsModel`
/// decides; this carries it into the shell.
@Observable
final class QuickSettingsModule: NotchModule {
    let id = ModuleID.quickSettings
    let tab: ModuleTab? = ModuleTab(
        symbol: "switch.2", titleKey: "tab.title", table: "QuickSettings", tint: .yellow)
    let model: QuickSettingsModel
    /// The durations of Don't Sleep, in place of the three tiles beside it.
    var showsChoices = false

    @ObservationIgnored let l10n: L10n
    /// What time it is for the views, so that snapshots do not move. Nil follows the clock.
    @ObservationIgnored let fixedDate: Date?
    @ObservationIgnored private let closePanel: () -> Void
    @ObservationIgnored private let openURL: (URL) -> Void
    @ObservationIgnored private var observers: [Task<Void, Never>] = []

    /// Making the real system parts reads nothing of the Mac.
    init(
        context: ModuleContext, sound: (any SoundSystem)? = nil, desktop: (any DesktopSettings)? = nil,
        sleep: (any SleepBlocking)? = nil, actions: (any QuickActions)? = nil,
        defaults: UserDefaults = .standard, fixedDate: Date? = nil, now: (() -> Date)? = nil,
        pause: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) },
        openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }
    ) {
        l10n = context.l10n
        self.fixedDate = fixedDate
        closePanel = context.closePanel
        self.openURL = openURL
        model = QuickSettingsModel(
            sound: sound ?? CoreAudioSound(), desktop: desktop ?? SystemDesktop(),
            sleep: sleep ?? SleepAssertion(name: "YallaNotch: Don't Sleep"),
            actions: actions ?? SystemActions(), defaults: defaults,
            now: now ?? { fixedDate ?? Date() }, pause: pause,
            closePanel: context.closePanel, setPinned: context.setPinned)
    }

    var headerAccessory: AnyView? {
        model.keepAwake.isOn ? AnyView(KeepAwakeSign(module: self)) : nil
    }

    /// The way to end Don't Sleep when the tab is hidden.
    var menuItem: ModuleMenuItem? {
        guard model.keepAwake.isOn else { return nil }
        return ModuleMenuItem(title: l10n("menu.keepAwakeOff", table: "QuickSettings")) { [model] in
            model.turnOffKeepAwake()
        }
    }

    func makeTabView() -> AnyView {
        AnyView(QuickSettingsTabView(module: self))
    }

    /// A sleep or a change of the clock may have passed the end of Don't Sleep.
    func start() {
        guard observers.isEmpty else { return }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)
        observe(NotificationCenter.default, .NSSystemClockDidChange)
    }

    func stop() {
        observers.forEach { $0.cancel() }
        observers = []
        model.stop()
    }

    func tabVisibilityChanged(_ visible: Bool) {
        if visible {
            model.shown()
            Task { await model.checkRefusals() }
        } else {
            showsChoices = false
            model.hidden()
        }
    }

    func choose(_ choice: KeepAwake.Choice) {
        model.choose(choice)
        showsChoices = false
    }

    func openAutomationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
        else { return }
        closePanel()
        openURL(url)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let self else { return }
                model.expireIfDue()
            }
        })
    }
}
