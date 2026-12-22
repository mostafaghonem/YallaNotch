import Foundation
import NotchCore
import Testing

struct ClaudeAgentsTests {
    private func parse(_ text: String) -> [ClaudeAgent]? { ClaudeAgents.parse(Data(text.utf8)) }

    @Test func readsBothKinds() throws {
        let agents = try #require(parse("""
            [{"sessionId":"aa-1","pid":41,"kind":"interactive","name":"Made up title","cwd":"/made/up/garden",
              "startedAt":1797936000000,"status":"busy","surprise":{"deep":true}},
             {"sessionId":"bb-2","id":"bb","kind":"background","name":"Another","cwd":"/made/up/",
              "startedAt":1797936000000,"state":"blocked"}]
            """))
        #expect(agents.count == 2)
        #expect(agents[0].id == "aa-1")
        #expect(agents[0].title == "Made up title")
        #expect(agents[0].folder == "garden")
        #expect(agents[0].pid == 41)
        #expect(agents[0].state == .working)
        #expect(agents[0].startedAt == Date(timeIntervalSince1970: 1_797_936_000))
        #expect(agents[1].state == .waiting)
        #expect(agents[1].pid == nil)
        #expect(agents[1].folder == "up")
    }

    @Test(arguments: [
        ("busy", nil, SessionState.working), ("idle", nil, .idle), ("waiting", nil, .waiting),
        (nil, "blocked", .waiting), (nil, "working", .working), (nil, "idle", .idle), ("busy", "blocked", .waiting),
        ("compacting", nil, nil), (nil, "done", nil), (nil, nil, nil),
    ] as [(String?, String?, SessionState?)])
    func statesAreNeverGuessed(status: String?, state: String?, expected: SessionState?) {
        #expect(ClaudeAgents.state(status: status, state: state) == expected)
    }

    @Test func oneBadEntryDoesNotLoseTheOthers() throws {
        let agents = try #require(parse(#"[1, "x", {"name":"no id"}, {"sessionId":"cc","name":7,"pid":"no"}]"#))
        #expect(agents.map(\.id) == ["cc"])
        #expect(agents[0].title == nil)
        #expect(agents[0].pid == nil)
    }

    @Test(arguments: [
        "Update available: 9.9\n[{\"sessionId\":\"a\"}]",
        "[warn] something [1] happened\n[{\"sessionId\":\"a\"}]\n",
        "[{\"sessionId\":\"a\"}]\ntrailing notice",
    ])
    func noticesAroundTheArrayAreSkipped(text: String) {
        #expect(parse(text)?.map(\.id) == ["a"])
    }

    @Test(arguments: ["", "Error: not logged in", "{\"sessionId\":\"a\"}", "[{\"sessionId\":\"a\"", "[1,2]",
                      "[{\"renamedId\":\"a\"}]"])
    func anythingElseIsUnreadable(text: String) {
        #expect(parse(text) == nil)
    }

    @Test func noSessionsIsAnAnswer() {
        #expect(parse("[]\n") == [])
    }

    @Test func titlesAreOneLineAndBounded() throws {
        let long = String(repeating: "a", count: 900)
        let agents = try #require(parse(#"[{"sessionId":"a","name":"  two\nlines\t here "},{"sessionId":"b","name":"\#(long)"},{"sessionId":"c","name":"   "}]"#))
        #expect(agents[0].title == "two lines here")
        #expect(agents[1].title?.count == 200)
        #expect(agents[2].title == nil)
    }
}

struct ClaudeTranscriptTests {
    private func latest(_ text: String) -> ClaudeTranscript.Latest? { ClaudeTranscript.latest(in: Data.lines(text)) }

    @Test func theLatestToolUseGivesItsDescription() {
        let text = Lines.toolUse("Bash", description: "Old step") + Lines.toolResult()
            + Lines.toolUse("Bash", description: "Run the made up tests") + Lines.toolResult()
        #expect(latest(text) == .step(.described("Run the made up tests")))
    }

    @Test(arguments: [
        ("Read", SessionStep.reading), ("NotebookRead", .reading), ("Edit", .editing), ("Write", .editing),
        ("Grep", .searching), ("Glob", .searching), ("WebSearch", .searching), ("Bash", .running),
        ("SomethingNew", .usingTool), ("mcp__server__send", .usingTool),
    ])
    func toolsWithoutADescriptionGetAGeneralLine(name: String, step: SessionStep) {
        #expect(latest(Lines.toolUse(name)) == .step(step))
    }

    /// Another tool's `description` can be private content rather than a summary of the step.
    @Test(arguments: ["mcp__calendar__create", "Write", "SomethingNew"])
    func onlyKnownToolsDescriptionsAreShown(name: String) {
        guard case .step(let step) = latest(Lines.toolUse(name, description: "made up private text")) else {
            Issue.record("no step")
            return
        }
        #expect(step != .described("made up private text"))
    }

    @Test func aNewPromptEndsTheOldStep() {
        #expect(latest(Lines.toolUse("Read") + Lines.toolResult() + Lines.prompt()) == .newTurn)
    }

    @Test func metaLinesSidechainsAndResultsAreNotPrompts() {
        let text = Lines.toolUse("Read") + Lines.prompt(meta: true) + Lines.prompt(sidechain: true)
            + Lines.toolResult() + Lines.toolUse("Bash", description: "Agent's own", sidechain: true)
            + Lines.json(["type": "custom-title", "customTitle": "made up"])
        #expect(latest(text) == .step(.reading))
    }

    @Test func brokenAndUnknownLinesAreSkipped() {
        let text = "half of a line}\n" + Lines.toolUse("Read") + "[1,2]\n" + Lines.json(["type": "new-kind"])
            + "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"tool_use\",\"na"
        #expect(latest(text) == .step(.reading))
    }

    @Test func nothingToSay() {
        #expect(latest("") == nil)
        #expect(latest(Lines.json(["type": "system"])) == nil)
    }

    @Test func descriptionsAreOneLine() {
        #expect(latest(Lines.toolUse("Bash", description: "one\n two")) == .step(.described("one two")))
    }
}

struct CodexFormatsTests {
    @Test func theLastIndexEntryWins() {
        let text = Lines.codexIndex("a", "First") + "broken\n" + Lines.codexIndex("b", "Other")
            + Lines.codexIndex("a", "Renamed") + Lines.json(["id": "c"])
        #expect(CodexFormats.titles(Data(text.utf8)) == ["a": "Renamed", "b": "Other"])
    }

    @Test func theFirstLineSaysWhoAndWhere() throws {
        let meta = try #require(CodexFormats.meta(Data(Lines.codexMeta(id: "a", cwd: "/x/orchard").utf8)))
        #expect(meta == CodexMeta(id: "a", folder: "orchard", isSubagent: false))
    }

    @Test func subagentsAreMarked() {
        #expect(CodexFormats.meta(Data(Lines.codexMeta(id: "a", thread: "subagent").utf8))?.isSubagent == true)
        let old = Lines.json(["type": "session_meta", "payload": ["id": "a", "source": ["subagent": "review"]]])
        #expect(CodexFormats.meta(Data(old.utf8))?.isSubagent == true)
    }

    @Test(arguments: ["", "{\"type\":\"session_me", "{\"type\":\"event_msg\",\"payload\":{\"id\":\"a\"}}",
                      "{\"type\":\"session_meta\",\"payload\":{}}"])
    func otherFirstLinesGiveNothing(line: String) {
        #expect(CodexFormats.meta(Data(line.utf8)) == nil)
    }

    private func latest(_ text: String) -> CodexFormats.Latest? { CodexFormats.latest(in: Data.lines(text)) }

    @Test func theLastTurnEventSaysWhetherItRuns() {
        #expect(latest(Lines.event("task_complete") + Lines.event("task_started"))
            == CodexFormats.Latest(isRunning: true, step: nil))
        #expect(latest(Lines.event("task_started") + Lines.codexCall("shell") + Lines.event("task_complete"))
            == CodexFormats.Latest(isRunning: false, step: nil))
        #expect(latest(Lines.event("task_started") + Lines.event("turn_aborted"))?.isRunning == false)
        #expect(latest(Lines.event("token_count")) == nil)
    }

    @Test(arguments: [
        (Lines.codexCall("exec_command"), SessionStep.running), (Lines.codexCall("shell"), .running),
        (Lines.codexCall("apply_patch", type: "custom_tool_call"), .editing),
        (Lines.codexCall("view_image"), .reading), (Lines.codexCall("something_new"), .usingTool),
        (Lines.codexCall("exec", type: "custom_tool_call", input: "const r = await tools.exec_command({})"), .running),
        (Lines.codexCall("exec", type: "custom_tool_call", input: "await tools.apply_patch(p)"), .editing),
        (Lines.codexCall("exec", type: "custom_tool_call", input: "await tools.web__run({})"), .searching),
        (Lines.codexCall("exec", type: "custom_tool_call", input: "text"), .running),
        (Lines.json(["type": "response_item", "payload": ["type": "web_search_call"]]), .searching),
        (Lines.json(["type": "response_item", "payload": ["type": "local_shell_call"]]), .running),
    ])
    func callsGiveGeneralLines(line: String, step: SessionStep) {
        #expect(latest(Lines.event("task_started") + line) == CodexFormats.Latest(isRunning: true, step: step))
    }

    /// The start of a long turn can be further back than the tail: then the state is not known.
    @Test func aCallWithoutATurnEventKeepsOnlyTheStep() {
        #expect(latest(Lines.codexCall("shell")) == CodexFormats.Latest(isRunning: nil, step: .running))
    }

    @Test func runningGoesStale() {
        let now = Date(timeIntervalSince1970: 100_000)
        #expect(CodexFormats.state(isRunning: true, changed: now.addingTimeInterval(-600), now: now) == .working)
        #expect(CodexFormats.state(isRunning: true, changed: now.addingTimeInterval(-601), now: now) == nil)
        #expect(CodexFormats.state(isRunning: false, changed: now.addingTimeInterval(-9000), now: now) == .idle)
        #expect(CodexFormats.state(isRunning: nil, changed: now, now: now) == nil)
    }
}
