import Foundation
import NotchCore
import Observation

/// What one display's surface shows.
@Observable
final class SurfaceModel {
    let layout: SurfaceLayout
    private var machine: PresentationMachine
    var alert: NotchAlert?
    /// Set from outside, from the modules' pills.
    var activePill: PillKind?

    @ObservationIgnored private let deadline = DeadlineTask()
    /// Called after events are handled. The flag says that they opened the surface.
    @ObservationIgnored var didHandleEvents: ((SurfaceModel, [PresentationMachine.Event], _ didOpen: Bool) -> Void)?

    init(layout: SurfaceLayout, opensOnHover: Bool) {
        self.layout = layout
        machine = PresentationMachine(opensOnHover: opensOnHover)
    }

    var state: SurfaceState {
        if machine.isExpanded { return .expanded }
        if alert != nil { return .alert }
        return activePill != nil ? .pill : .idle
    }

    var isExpanded: Bool { machine.isExpanded }

    var opensOnHover: Bool {
        get { machine.opensOnHover }
        set {
            machine.opensOnHover = newValue
            scheduleDeadline()
        }
    }

    func send(_ event: PresentationMachine.Event) {
        send([event])
    }

    /// Handles all the events before anyone reacts, so no one sees a state in between.
    func send(_ events: [PresentationMachine.Event]) {
        let wasExpanded = isExpanded
        for event in events { apply(event) }
        didHandleEvents?(self, events, !wasExpanded && isExpanded)
    }

    /// Like `send`, but without telling the owner.
    func apply(_ event: PresentationMachine.Event) {
        machine.handle(event, now: Date())
        // Always, even if the deadline did not move: an early wake-up does nothing and must be repeated.
        scheduleDeadline()
    }

    func invalidate() {
        didHandleEvents = nil
        deadline.cancel()
    }

    private func scheduleDeadline() {
        deadline.schedule(machine.deadline) { [weak self] in
            self?.send(.deadlineReached)
        }
    }
}
