import Foundation
import NotchCore

final class MCPActions {
    private weak var host: ModuleHost?
    private weak var displays: DisplayCoordinator?
    private var lastAlert: NotchAlert.ID?

    init(host: ModuleHost, displays: DisplayCoordinator) {
        self.host = host
        self.displays = displays
    }

    func perform(_ command: MCPCommand) throws -> MCPReply {
        guard let host, let displays else { throw MCPFailure.unavailable }
        func module<T: NotchModule>(_ type: T.Type) throws -> T {
            guard let installed = host.modules.first(where: { $0 is T }) as? T else {
                throw MCPFailure.unavailable
            }
            return installed
        }

        let settings = host.settings
        switch command {
        case .day(let requested):
            let now = Date()
            let calendar = Calendar.current
            let day = requested ?? TaskDay(now, calendar: calendar)
            let window = try MCPDay.window(day, in: calendar)
            return try .json(MCPDay.read(
                day: day, now: now, calendar: calendar, city: settings.prayerCity,
                method: settings.prayerMethod, asr: settings.asrRule,
                plan: module(TasksModule.self).store.plan,
                busy: module(CalendarModule.self).mcpBusy(in: window),
                timer: module(TimerModule.self).engine))
        case .add(let rows):
            return try .json(["added": module(TasksModule.self).addFromMCP(rows)])
        case .completion(let id, let done):
            struct Completion: Encodable { let id: UUID; let done: Bool }
            try module(TasksModule.self).completeFromMCP(id: id, done: done)
            return try .json(Completion(id: id, done: done))
        case .start(let minutes):
            struct Focus: Encodable { let minutes: Int; let endsAt: String }
            let end = try module(TimerModule.self).startMCPFocus(minutes: minutes)
            let formatter = ISO8601DateFormatter()
            formatter.timeZone = .current
            return try .json(Focus(minutes: minutes, endsAt: formatter.string(from: end)))
        case .stop:
            return try .json(["stopped": module(TimerModule.self).stopMCPFocus()])
        case .alert(let text):
            let alert = try MCPAlert.make(text: text, now: Date(), enabled: settings.isOn(.aiMessage))
            lastAlert = alert.id
            displays.post(alert)
            return try .json(["accepted": true])
        }
    }

    func clearAlerts() {
        if let lastAlert { displays?.retract(lastAlert) }
        lastAlert = nil
    }
}
