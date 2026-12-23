import AppKit
import NotchCore
import Observation

/// One panel per screen, and what they share: the alert queue, the pill and the mouse tracker.
final class DisplayCoordinator: NSObject {
    private let settings: AppSettings
    private let host: ModuleHost
    /// In screen order.
    private var controllers: [(display: CGDirectDisplayID, controller: PanelController)] = []
    private var queue = AlertQueue()
    private var announcer = AlertAnnouncer()
    /// The alert last logged as on screen.
    private var loggedAlert: NotchAlert.ID?
    private let alertDeadline = DeadlineTask()
    private var observers: [Task<Void, Never>] = []
    private lazy var tracker = MouseTracker(
        surfaces: { [weak self] in self?.controllers.map(\.controller) ?? [] },
        // A hidden tray must not be opened by a drag, which then counts as any other drag.
        acceptsFileDrags: { [weak self] in self?.settings.isShown(.tray) ?? false })
    #if DEBUG
    private var loggedStates: [CGDirectDisplayID: SurfaceState] = [:]
    #endif

    var activePill: PillKind? {
        didSet {
            for entry in controllers { entry.controller.model.activePill = activePill }
            refresh()
        }
    }

    init(settings: AppSettings, host: ModuleHost) {
        self.settings = settings
        self.host = host
        super.init()
    }

    func start() {
        rebuild()
        tracker.start()
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { $0.rebuild() }
        // The pointer can move unheard across these.
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification) { $0.tracker.sync() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification) { $0.tracker.sync() }
        observeSettings()
        observePill()
        host.pinningChanged = { [weak self] isPinned in
            self?.controllers.forEach { $0.controller.model.send(.setPinned(isPinned)) }
        }
    }

    func stop() {
        host.pinningChanged = nil
        host.setSurfaceExpanded(false)
        observers.forEach { $0.cancel() }
        observers = []
        tracker.stop()
        alertDeadline.cancel()
        controllers.forEach { $0.controller.close() }
        controllers = []
    }

    func post(_ alert: NotchAlert) {
        log("posted", alert.kind)
        guard !settings.disabledAlerts.contains(alert.kind) else {
            log("dropped, switched off", alert.kind)
            return
        }
        queue.enqueue(alert, now: Date())
        refresh()
    }

    func update(_ alert: NotchAlert) {
        queue.update(alert)
        refresh()
    }

    func retract(_ alert: NotchAlert.ID) {
        queue.withdraw(alert, now: Date())
        refresh()
    }

    /// Closes every open surface, as Escape does, also one that a module holds open. A pointer
    /// still over it opens it again only after it has left.
    func closeSurfaces() {
        for entry in controllers where entry.controller.model.isExpanded {
            // Without a pointer to report that it left, say so, or the next hover is ignored: VoiceOver
            // opens a surface the pointer never entered. A pointer really over it sends no new entry.
            entry.controller.model.send([.escape, .pointerExited])
        }
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name,
        action: @escaping (DisplayCoordinator) -> Void
    ) {
        let notifications = center.notifications(named: name).map { _ in () }
        observers.append(Task { [weak self] in
            for await _ in notifications {
                guard let self else { return }
                action(self)
            }
        })
    }

    private func observeSettings() {
        let changes = Observations { [settings] in
            (settings.showsOnAllDisplays, settings.opensOnHover, settings.disabledAlerts, settings.hiddenTabs)
        }
        observers.append(Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                for entry in controllers { entry.controller.model.opensOnHover = settings.opensOnHover }
                // A switched-off alert goes at once, showing or waiting.
                for kind in queue.drop(settings.disabledAlerts, now: Date()) { log("dropped, switched off", kind) }
                // Ends in `refresh`, which also tells a module whose tab was just hidden.
                rebuild()
            }
        })
    }

    private func observePill() {
        let kinds = Observations { [host] in host.pill?.kind }
        observers.append(Task { [weak self] in
            for await kind in kinds {
                guard let self else { return }
                // A pill may change without changing its kind, which needs no new hit test.
                if kind != activePill { activePill = kind }
            }
        })
    }

    /// Matches the panels to the screens, keeping those whose screen did not change.
    private func rebuild() {
        var old = Dictionary(uniqueKeysWithValues: controllers.map { ($0.display, $0.controller) })
        var new: [(display: CGDirectDisplayID, controller: PanelController)] = []
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        var screens: [(display: CGDirectDisplayID, screen: NSScreen)] = []
        for screen in NSScreen.screens {
            guard let display = screen.deviceDescription[key] as? CGDirectDisplayID,
                !screens.contains(where: { $0.display == display })
            else { continue }
            screens.append((display, screen))
        }
        let shown = DisplayChoice.shown(screens, showsOnAll: settings.showsOnAllDisplays) {
            CGDisplayIsBuiltin($0.display) != 0
        }
        for (display, screen) in shown {
            let geometry = NotchGeometry(
                screenFrame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                auxiliaryTopLeft: screen.auxiliaryTopLeftArea, auxiliaryTopRight: screen.auxiliaryTopRightArea,
                menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY)
            if let controller = old[display], controller.geometry == geometry {
                old[display] = nil
                // macOS may have moved the window while the displays changed.
                controller.panel.setFrame(controller.model.layout.panelFrame, display: true)
                controller.panel.orderFrontRegardless()
                new.append((display, controller))
            } else {
                new.append((display, makeController(geometry: geometry)))
            }
        }
        old.values.forEach { $0.close() }
        controllers = new
        #if DEBUG
        loggedStates = loggedStates.filter { entry in old[entry.key] == nil }
        shellLog.debug("displays rebuilt, panels=\(new.count)")
        #endif
        refresh()
    }

    private func makeController(geometry: NotchGeometry) -> PanelController {
        let controller = PanelController(
            geometry: geometry, host: host, opensOnHover: settings.opensOnHover,
            pointerMoved: { [weak self] in self?.tracker.sync() },
            showMenu: { [weak self] event, view in self?.showMenu(for: event, in: view) })
        controller.model.activePill = activePill
        controller.model.alertClicked = { [weak host] in host?.alertClicked($0) ?? false }
        controller.model.selectAlertTab = { [weak host] in host?.selectForAlert($0) }
        controller.model.dismissAlert = { [weak self] in self?.dismiss($0) }
        controller.model.didHandleEvents = { [weak self] model, events, didOpen in
            self?.surfaceChanged(model, events: events, didOpen: didOpen)
        }
        if host.isPinned { controller.model.apply(.setPinned(true)) }
        return controller
    }

    private func surfaceChanged(_ model: SurfaceModel, events: [PresentationMachine.Event], didOpen: Bool) {
        // By hover, click or VoiceOver. Before `refresh`, so no other tab shows first.
        if didOpen, let tab = queue.current?.tab { host.selectForAlert(tab) }
        // Also when already open on another tab, and over an alert's. Ignored without a tray tab.
        if events.contains(.fileDragEntered) { host.select(.tray) }
        if didOpen {
            for entry in controllers where entry.controller.model !== model && entry.controller.model.isExpanded {
                entry.controller.model.apply(.escape)
                // The pointer is on the display that opened, or VoiceOver is, so not on this one.
                entry.controller.model.apply(.pointerExited)
            }
        }
        refresh()
    }

    private func dismiss(_ alert: NotchAlert.ID) {
        queue.dismiss(alert, now: Date())
        refresh()
    }

    private func alertDeadlineReached() {
        queue.deadlineReached(now: Date())
        refresh()
    }

    /// Brings everything that depends on the states up to date, then hit tests once.
    private func refresh() {
        let isExpanded = controllers.contains { $0.controller.model.isExpanded }
        host.setSurfaceExpanded(isExpanded)
        for (display, controller) in controllers {
            controller.model.alert = queue.current
            controller.panel.allowsKey = controller.model.isExpanded
            #if DEBUG
            let state = controller.model.state
            if loggedStates[display] != state {
                loggedStates[display] = state
                shellLog.debug("panel \(controller.panel.windowNumber) state=\(String(describing: state), privacy: .public) key=\(controller.panel.isKeyWindow)")
            }
            #endif
        }
        logAlerts()
        // Here, not in a view, so that it is said once however many displays show it.
        if let text = announcer.announcement(for: queue.current) { announce(text) }
        alertDeadline.schedule(queue.deadline) { [weak self] in
            self?.alertDeadlineReached()
        }
        tracker.sync()
    }

    private func logAlerts() {
        for kind in queue.takeStale() { log("dropped, stale", kind) }
        guard let current = queue.current, current.id != loggedAlert else { return }
        loggedAlert = current.id
        log("on screen", current.kind)
    }

    /// The kind only: what an alert says is the user's own. Kept in release builds, as an alert
    /// that never showed cannot be looked into otherwise.
    private func log(_ event: String, _ kind: AlertKind) {
        alertLog.notice("\(event, privacy: .public): \(kind.rawValue, privacy: .public)")
    }

    private func announce(_ text: String) {
        NSAccessibility.post(
            element: NSApplication.shared, notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    private func showMenu(for event: NSEvent, in view: NSView) {
        let menu = NSMenu()
        menu.userInterfaceLayoutDirection = host.l10n.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        for item in host.modules.compactMap(\.menuItem) {
            let entry = menu.addItem(withTitle: item.title, action: #selector(runModuleItem), keyEquivalent: "")
            entry.target = self
            entry.representedObject = item
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let settingsItem = menu.addItem(
            withTitle: host.l10n("menu.settings", table: "Shell"),
            action: #selector(openSettings), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: host.l10n("menu.quit", table: "Shell"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        // Returns when the menu closes. The monitors hear nothing until then.
        NSMenu.popUpContextMenu(menu, with: event, for: view)
        tracker.sync()
    }

    @objc private func runModuleItem(_ sender: NSMenuItem) {
        (sender.representedObject as? ModuleMenuItem)?.action()
    }

    @objc private func openSettings() {
        host.openSettings()
    }
}
