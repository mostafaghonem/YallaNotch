import Foundation
import CoreFoundation

public struct MCPNewTask: Equatable, Sendable {
    public let title: String
    public let day: TaskDay
    public let start, end: ClockTime

    public init(title: String, day: TaskDay, start: ClockTime, end: ClockTime) {
        self.title = title
        self.day = day
        self.start = start
        self.end = end
    }
}

public enum MCPCommand: Equatable, Sendable {
    case day(TaskDay?), add([MCPNewTask]), completion(UUID, Bool)
    case start(Int), stop, alert(String)
}

public enum MCPRequest: Codable, Equatable, Sendable {
    case list, call(name: String, arguments: Data)
}

public enum MCPReply: Codable, Equatable, Sendable {
    case success(Data), failure(MCPFailure)

    public static func json<T: Encodable>(_ value: T) throws -> MCPReply {
        .success(try JSONEncoder().encode(value))
    }
}

public enum MCPFailure: String, Error, Codable, Equatable, Sendable {
    case unknownTool, invalidInput, unavailable, missingTask, editing, saveFailed
    case timerBusy, alertsOff, tooLarge, outcomeUnknown
}

public enum MCPTools {
    private typealias Object = [String: Any]
    private static let maxTasks = 30
    private static let maxAlertScalars = 60
    private static let focus = PomodoroSetting.focus.range
    private static let taskKeys: Set<String> = ["title", "date", "start", "end"]

    private enum Tool: String, CaseIterable {
        case getDay = "get_day"
        case addTasks = "add_tasks"
        case setDone = "set_task_done"
        case startFocus = "start_focus"
        case stopFocus = "stop_focus"
        case showAlert = "show_alert"

        var description: String {
            switch self {
            case .getDay:
                return "Read prayers, tasks, busy intervals and focus status for a date on this Mac. Defaults to today."
            case .addTasks:
                return "Schedule tasks for today or later in the Mac’s local time. An earlier end time means the next day."
            case .setDone:
                return "Mark an existing task complete or incomplete by its ID."
            case .startFocus:
                return "Start a single focus session when the timer is idle."
            case .stopFocus:
                return "Stop only an active focus session started through MCP."
            case .showAlert:
                return "Queue a one-line notch alert subject to the user’s alert settings."
            }
        }

        var schema: Object {
            let date: Object = ["type": "string", "format": "date", "pattern": "^[0-9]{4}-[0-9]{2}-[0-9]{2}$"]
            let time: Object = ["type": "string", "pattern": "^([01][0-9]|2[0-3]):[0-5][0-9]$"]
            switch self {
            case .getDay:
                return object(["date": date], optional: ["date"])
            case .addTasks:
                let task = object([
                    "title": [
                        "type": "string", "minLength": 1,
                        "description": "One visible line of up to \(TaskDraft.longestTitle) user-perceived characters before trimming."
                    ],
                    "date": date, "start": time, "end": time
                ])
                return object(["tasks": ["type": "array", "minItems": 1, "maxItems": maxTasks, "items": task]])
            case .setDone:
                return object(["id": ["type": "string", "format": "uuid"], "done": ["type": "boolean"]])
            case .startFocus:
                return object(["minutes": ["type": "integer", "minimum": focus.lowerBound, "maximum": focus.upperBound]])
            case .stopFocus:
                return object([:])
            case .showAlert:
                return object(["text": ["type": "string", "minLength": 1, "maxLength": maxAlertScalars]])
            }
        }
    }

    private static func object(_ properties: [String: Object], optional: Set<String> = []) -> Object {
        ["type": "object", "properties": properties, "required": Set(properties.keys).subtracting(optional).sorted(),
         "additionalProperties": false]
    }

    public static let names = Tool.allCases.map(\.rawValue)

    public static func schemas() throws -> Data {
        let tools: [Object] = Tool.allCases.map {
            ["name": $0.rawValue, "description": $0.description, "inputSchema": $0.schema]
        }
        return try JSONSerialization.data(withJSONObject: tools, options: .sortedKeys)
    }

    public static func decode(name: String, arguments: Data) throws -> MCPCommand {
        guard let tool = Tool(rawValue: name) else { throw MCPFailure.unknownTool }
        guard let fields = try? JSONSerialization.jsonObject(with: arguments) as? Object else {
            throw MCPFailure.invalidInput
        }
        switch tool {
        case .getDay:
            if fields.isEmpty { return .day(nil) }
            guard fields.count == 1 else { throw MCPFailure.invalidInput }
            return .day(try day(fields["date"]))
        case .addTasks:
            guard fields.count == 1, let tasks = fields["tasks"] as? [Object],
                  (1...maxTasks).contains(tasks.count) else { throw MCPFailure.invalidInput }
            return .add(try tasks.map(newTask))
        case .setDone:
            guard fields.count == 2, let value = fields["id"] as? String, let id = UUID(uuidString: value),
                  let done = fields["done"] as? NSNumber, CFGetTypeID(done) == CFBooleanGetTypeID()
            else { throw MCPFailure.invalidInput }
            return .completion(id, done.boolValue)
        case .startFocus:
            guard fields.count == 1, let number = fields["minutes"] as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID() else { throw MCPFailure.invalidInput }
            // A conversion through Double can round a fractional NSDecimalNumber to an integer.
            var value = number.decimalValue
            var integral = Decimal()
            NSDecimalRound(&integral, &value, 0, .plain)
            guard value == integral, let minutes = Int(exactly: number), focus.contains(minutes)
            else { throw MCPFailure.invalidInput }
            return .start(minutes)
        case .stopFocus:
            guard fields.isEmpty else { throw MCPFailure.invalidInput }
            return .stop
        case .showAlert:
            guard fields.count == 1, let text = fields["text"] as? String,
                  text.unicodeScalars.count <= maxAlertScalars else { throw MCPFailure.invalidInput }
            return .alert(try line(text))
        }
    }

    private static func newTask(_ fields: Object) throws -> MCPNewTask {
        guard Set(fields.keys) == taskKeys, let title = fields["title"] as? String,
              title.count <= TaskDraft.longestTitle else { throw MCPFailure.invalidInput }
        let start = try time(fields["start"])
        let end = try time(fields["end"])
        guard start != end else { throw MCPFailure.invalidInput }
        return MCPNewTask(title: try line(title), day: try day(fields["date"]), start: start, end: end)
    }

    private static func line(_ text: String) throws -> String {
        let forbidden = CharacterSet.controlCharacters.union(.newlines)
        guard !text.unicodeScalars.contains(where: forbidden.contains),
              let cleaned = TaskDraft.cleaned(text) else { throw MCPFailure.invalidInput }
        return cleaned
    }

    private static func day(_ value: Any?) throws -> TaskDay {
        guard let date = value as? String, date.utf8.count == 10 else { throw MCPFailure.invalidInput }
        let parts = date.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.utf8.count) == [4, 2, 2], parts.joined().utf8.allSatisfy({ (48...57).contains($0) }),
              let year = Int(parts[0]), year > 0, let month = Int(parts[1]), let day = Int(parts[2])
        else { throw MCPFailure.invalidInput }
        let result = TaskDay(year: year, month: month, day: day)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard result.start(in: calendar) != nil else { throw MCPFailure.invalidInput }
        return result
    }

    private static func time(_ value: Any?) throws -> ClockTime {
        guard let time = value as? String, time.utf8.count == 5 else { throw MCPFailure.invalidInput }
        let parts = time.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.map(\.utf8.count) == [2, 2], parts.joined().utf8.allSatisfy({ (48...57).contains($0) }),
              let hour = Int(parts[0]), let minute = Int(parts[1]), let result = ClockTime(hour: hour, minute: minute)
        else { throw MCPFailure.invalidInput }
        return result
    }
}
