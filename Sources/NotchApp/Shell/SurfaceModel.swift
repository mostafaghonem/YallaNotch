import Foundation
import NotchCore
import Observation

/// What one display's surface shows.
@Observable
final class SurfaceModel {
    let layout: SurfaceLayout
    private var machine: PresentationMachine
    @ObservationIgnored private var pressGate = AlertPressGate()
    var alert: NotchAlert? {
        didSet {
            // Once for each alert, or change of one. The last width stays while it goes.
            if let alert, alert != oldValue {
                let needs = measure(alert)
                alertWing = layout.alertWing(for: needs)
                alertFitsOneLine = layout.alertFitsOneLine(needs)
            }
            updateHover()
        }
    }
    /// The width of each side of the alert, and whether its message keeps to one line there.
    private(set) var alertWing = SurfaceLayout.alertWings.lowerBound
    private(set) var alertFitsOneLine = true
    /// The user's choice. An alert that takes clicks overrides it while it shows.
    var opensOnHover: Bool {
        didSet { updateHover() }
    }
    /// Set from outside, from the modules' pills.
    var activePill: PillKind?
    /// Whose name shows under the tab bar.
    private(set) var tabLabel = TabLabelTimer()

    @ObservationIgnored private let measure: (NotchAlert) -> AlertNeeds
    @ObservationIgnored private let deadline = DeadlineTask()
    @ObservationIgnored private let labelDeadline = DeadlineTask()
    /// Called after events are handled. The flag says that they opened the surface.
    @ObservationIgnored var didHandleEvents: ((SurfaceModel, [PresentationMachine.Event], _ didOpen: Bool) -> Void)?
    /// A click on an alert, closed or in the open surface. True means a module dealt with it.
    @ObservationIgnored var alertClicked: ((NotchAlert) -> Bool)?
    /// Selects the tab an alert names, on a click in the open surface.
    @ObservationIgnored var selectAlertTab: ((ModuleID) -> Void)?
    /// Takes an alert that was dealt with off the screen.
    @ObservationIgnored var dismissAlert: ((NotchAlert.ID) -> Void)?
    /// Ends what is being typed, as the first Escape does. False when nothing was.
    @ObservationIgnored var cancelEditing: (() -> Bool)?

    init(layout: SurfaceLayout, opensOnHover: Bool, measure: @escaping (NotchAlert) -> AlertNeeds) {
        self.layout = layout
        self.measure = measure
        self.opensOnHover = opensOnHover
        machine = PresentationMachine(opensOnHover: opensOnHover)
    }

    var state: SurfaceState {
        if machine.isExpanded { return .expanded }
        if alert != nil { return .alert }
        return activePill != nil ? .pill : .idle
    }

    var isExpanded: Bool { machine.isExpanded }

    /// The size the surface is drawn at, which the hit region follows too.
    func surfaceSize(for state: SurfaceState) -> CGSize {
        layout.surfaceSize(for: state, alertWing: alertWing)
    }

    func hitRegion(tabs: Int) -> HitRegion {
        layout.hitRegion(for: state, tabs: tabs, alertWing: alertWing)
    }

    func send(_ event: PresentationMachine.Event) {
        send([event])
    }

    /// Handles all the events before anyone reacts, so no one sees a state in between.
    func send(_ events: [PresentationMachine.Event]) {
        let wasExpanded = isExpanded
        // The alert that is on screen now, whatever handling the events does to it.
        let onScreen = alert
        var dealtWith: NotchAlert.ID?
        for event in events {
            if event == .clicked { pressGate.pressBegan(surfaceWasExpanded: isExpanded) }
            if event == .clicked, !isExpanded, let onScreen, alertClicked?(onScreen) == true {
                dealtWith = onScreen.id
                // Stays closed: this drops a hover that the same pointer sample started.
                apply(.escape)
            } else {
                apply(event)
            }
        }
        didHandleEvents?(self, events, !wasExpanded && isExpanded)
        // Last, so that the alert holds hover off until every event is handled.
        if let dealtWith { dismissAlert?(dealtWith) }
    }

    /// The mouse on the open alert's button.
    func pressOpenAlert() {
        if pressGate.lets { clickOpenAlert() }
    }

    /// A click on the alert that stands in the open surface. Not through `send`: a click event does
    /// nothing to an open surface, and the way a closed one deals with an alert would shut it.
    func clickOpenAlert() {
        guard isExpanded, let alert, alert.takesClickInOpenPanel else { return }
        switch OpenAlertClick(alert, moduleDealtWithIt: alertClicked?(alert) == true) {
        case .dealtWith: break
        case .selectTab(let tab): selectAlertTab?(tab)
        case .ignored: return
        }
        dismissAlert?(alert.id)
    }

    /// Like `send`, but without telling the owner.
    func apply(_ event: PresentationMachine.Event) {
        machine.handle(event, now: Date())
        // Always, even if the deadline did not move: an early wake-up does nothing and must be repeated.
        scheduleDeadline()
        // The bar goes with the surface, and no exit is heard from a tab that has gone.
        if !isExpanded && tabLabel != TabLabelTimer() {
            tabLabel = TabLabelTimer()
            labelDeadline.cancel()
        }
    }

    func hoverTab(_ tab: ModuleID, _ isOver: Bool) {
        updateTabLabel { $0.hover(tab, isOver: isOver, now: Date()) }
    }

    func focusTab(_ tab: ModuleID?) {
        updateTabLabel { $0.focus(tab, now: Date()) }
    }

    private func updateTabLabel(_ change: (inout TabLabelTimer) -> Void) {
        var next = tabLabel
        change(&next)
        if next != tabLabel { tabLabel = next }
        labelDeadline.schedule(next.deadline) { [weak self] in
            self?.updateTabLabel { $0.deadlineReached(now: Date()) }
        }
    }

    func invalidate() {
        didHandleEvents = nil
        alertClicked = nil
        selectAlertTab = nil
        dismissAlert = nil
        cancelEditing = nil
        deadline.cancel()
        labelDeadline.cancel()
    }

    private func updateHover() {
        let allowed = opensOnHover && alert?.handlesClick != true
        guard allowed != machine.opensOnHover else { return }
        machine.opensOnHover = allowed
        scheduleDeadline()
    }

    private func scheduleDeadline() {
        deadline.schedule(machine.deadline) { [weak self] in
            self?.send(.deadlineReached)
        }
    }
}
