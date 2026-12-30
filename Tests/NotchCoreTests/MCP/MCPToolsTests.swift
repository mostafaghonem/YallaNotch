import Foundation
import Testing
import NotchCore

struct MCPToolsTests {
    private func decode(_ name: String, _ json: String) throws -> MCPCommand {
        try MCPTools.decode(name: name, arguments: Data(json.utf8))
    }

    @Test func onlyExplicitToolsAndTypes() throws {
        #expect(MCPTools.names == ["get_day", "add_tasks", "set_task_done", "start_focus", "stop_focus", "show_alert"])
        #expect(try decode("start_focus", #"{"minutes":25}"#) == .start(25))
        for name in ["delete_task", "run_command", "get_notes", "stop_session"] {
            #expect(throws: MCPFailure.unknownTool) { try decode(name, "{}") }
        }
        for minutes in [5, 120] {
            #expect(try decode("start_focus", "{\"minutes\":\(minutes)}") == .start(minutes))
        }
        for bad in [#"{"minutes":true}"#, #"{"minutes":121}"#, #"{"minutes":4}"#, #"{"minutes":5.5}"#,
                    #"{"minutes":5.00000000000000001}"#, #"{"minutes":"5"}"#, #"{"minutes":5,"delete":true}"#, "{}", "[]", "{"] {
            #expect(throws: MCPFailure.invalidInput) { try decode("start_focus", bad) }
        }
        #expect(try decode("stop_focus", "{}") == .stop)
        #expect(throws: MCPFailure.invalidInput) { try decode("stop_focus", #"{"id":1}"#) }
        let id = UUID()
        #expect(try decode("set_task_done", #"{"id":"\#(id)","done":false}"#) == .completion(id, false))
        for bad in [#"{"id":"\#(id)","done":1}"#, #"{"id":"bad","done":true}"#, #"{"id":"\#(id)"}"#] {
            #expect(throws: MCPFailure.invalidInput) { try decode("set_task_done", bad) }
        }
    }

    @Test func dates() throws {
        #expect(try decode("get_day", "{}") == .day(nil))
        #expect(try decode("get_day", #"{"date":"2024-02-29"}"#) == .day(TaskDay(year: 2024, month: 2, day: 29)))
        for bad in [#"{"date":"2025-02-29"}"#, #"{"date":"2024-2-29"}"#, #"{"date":null}"#,
                    #"{"date":"0000-01-01"}"#, #"{"extra":true}"#] {
            #expect(throws: MCPFailure.invalidInput) { try decode("get_day", bad) }
        }
    }

    @Test func batches() throws {
        let item = #"{"title":"  عمل  ","date":"2024-02-29","start":"23:00","end":"01:00"}"#
        for count in [0, 1, 30, 31] {
            let batch = Array(repeating: item, count: count).joined(separator: ",")
            let json = #"{"tasks":[\#(batch)]}"#
            if count == 0 || count == 31 {
                #expect(throws: MCPFailure.invalidInput) { try decode("add_tasks", json) }
            } else {
                let task = MCPNewTask(title: "عمل", day: TaskDay(year: 2024, month: 2, day: 29),
                                      start: try #require(ClockTime(hour: 23, minute: 0)),
                                      end: try #require(ClockTime(hour: 1, minute: 0)))
                #expect(try decode("add_tasks", json) == .add(Array(repeating: task, count: count)))
            }
        }
        for bad in [item.replacingOccurrences(of: "2024", with: "2025"),
                    item.replacingOccurrences(of: "23:00", with: "24:00"),
                    item.replacingOccurrences(of: "01:00", with: "23:00"),
                    item.replacingOccurrences(of: "01:00", with: "1:00"),
                    item.replacingOccurrences(of: "{", with: #"{"id":"injected","#)] {
            #expect(throws: MCPFailure.invalidInput) { try decode("add_tasks", #"{"tasks":[\#(item),\#(bad)]}"#) }
        }
    }

    @Test func textLimitsBeforeTrimming() throws {
        func task(_ title: String) -> String {
            #"{"tasks":[{"title":"\#(title)","date":"2026-01-01","start":"09:00","end":"10:00"}]}"#
        }
        let title = String(repeating: "بَ", count: 200)
        let alert = String(repeating: "بَ", count: 30)
        #expect(try decode("show_alert", #"{"text":"\#(alert)"}"#) == .alert(alert))
        for bad in ["", "  ", #"\nwork"#, #"work\u0001"#, #"work\u2028next"#, #"\u200b"#] {
            #expect(throws: MCPFailure.invalidInput) { try decode("add_tasks", task(bad)) }
            #expect(throws: MCPFailure.invalidInput) { try decode("show_alert", #"{"text":"\#(bad)"}"#) }
        }
        #expect(throws: MCPFailure.invalidInput) { try decode("add_tasks", task(title + " ")) }
        #expect(throws: MCPFailure.invalidInput) { try decode("show_alert", #"{"text":"\#(alert) "}"#) }
    }

    @Test func schemas() throws {
        typealias Object = [String: Any]
        let tools = try #require(JSONSerialization.jsonObject(with: MCPTools.schemas()) as? [Object])
        #expect(tools.compactMap { $0["name"] as? String } == MCPTools.names)
        for tool in tools {
            #expect((tool["description"] as? String)?.isEmpty == false)
        }
        func fields(_ schema: Object, _ keys: Set<String>, optional: Set<String> = []) throws -> Object {
            #expect(schema["type"] as? String == "object")
            #expect(schema["additionalProperties"] as? Bool == false)
            #expect(Set(schema["required"] as? [String] ?? []) == keys.subtracting(optional))
            guard let properties = schema["properties"] as? Object else {
                Issue.record("Missing schema properties")
                return [:]
            }
            #expect(Set(properties.keys) == keys)
            return properties
        }
        let inputs = try tools.map { try #require($0["inputSchema"] as? Object) }
        _ = try fields(inputs[0], ["date"], optional: ["date"])
        let tasks = try #require(fields(inputs[1], ["tasks"])["tasks"] as? Object)
        #expect(tasks["minItems"] as? Int == 1)
        #expect(tasks["maxItems"] as? Int == 30)
        let item = try #require(tasks["items"] as? Object)
        let title = try #require(fields(item, ["title", "date", "start", "end"])["title"] as? Object)
        #expect(title["minLength"] as? Int == 1)
        let arabic = String(repeating: "بَ", count: 200)
        #expect(arabic.unicodeScalars.count == 400)
        #expect(title["maxLength"] == nil)
        #expect((title["description"] as? String)?.contains("\(arabic.count) user-perceived characters") == true)
        _ = try decode("add_tasks", #"{"tasks":[{"title":"\#(arabic)","date":"2026-01-01","start":"09:00","end":"10:00"}]}"#)
        _ = try fields(inputs[2], ["id", "done"])
        let minutes = try #require(fields(inputs[3], ["minutes"])["minutes"] as? Object)
        #expect(minutes["type"] as? String == "integer")
        #expect(minutes["minimum"] as? Int == 5)
        #expect(minutes["maximum"] as? Int == 120)
        _ = try fields(inputs[4], [])
        let text = try #require(fields(inputs[5], ["text"])["text"] as? Object)
        #expect(text["minLength"] as? Int == 1)
        #expect(text["maxLength"] as? Int == 60)
    }

    @Test func wireValues() throws {
        let request = MCPRequest.call(name: "stop_focus", arguments: Data("{}".utf8))
        #expect(try JSONDecoder().decode(MCPRequest.self, from: JSONEncoder().encode(request)) == request)
        let reply = try MCPReply.json(["text": "عمل"])
        guard case let .success(bytes) = reply else { Issue.record("Expected success"); return }
        #expect(try JSONDecoder().decode([String: String].self, from: bytes) == ["text": "عمل"])
        #expect(try JSONDecoder().decode(MCPReply.self, from: JSONEncoder().encode(reply)) == reply)
    }
}
