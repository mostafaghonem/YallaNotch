# YallaNotch Local MCP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let Claude Code, Claude Desktop and other local MCP clients plan around prayers, change scheduled tasks directly, run focus sessions and request a notch alert after the user opts in.

**Architecture:** A client starts the existing YallaNotch executable with `--mcp`. This headless process speaks MCP over standard input and output and forwards tool requests through a private Unix socket to the running app. The app checks consent, validates arguments and calls its existing modules on the main actor, keeping one owner of each piece of state.

**Tech Stack:** Swift tools 6.2, Swift 6, SwiftPM, macOS 26+, Foundation, Darwin, Dispatch, SwiftUI, AppKit, EventKit and Swift Testing. No new dependencies.

**Spec:** [Feature contract in this file](#feature-contract) and [YallaNotch product constraints](../../../PRODUCT.md). Baseline `v0.2.1`, commit `5c65cc9`. This plan covers one integration. Read the contract before starting a task.

## Global Constraints

- The integration is off by default. Only the user can turn it on in **Settings → Connections / الربط**.
- **User decision, 2026-12-29.** Apply task changes directly once enabled. No extra confirmation in YallaNotch. Clients retain their own permission controls.
- Six tools only. No deletion, replacement of existing task text, general file access, shell commands, settings changes, session control, access to notes, clipboard or tray, or calendar writes through MCP.
- The app must be running. No TCP listener, cloud service, model credentials, new macOS permissions or background daemon. Avoid logging arguments, results, client-provided text and paths.
- Keep Swift 6 isolation, `NotchApp` defaulting to `MainActor` and logic tests in `NotchCoreTests`. Run blocking socket I/O off the main actor.
- Arabic and English are equals. Respect right-to-left layout, VoiceOver, Reduce Motion, Reduce Transparency and Increase Contrast. Preserve typing, menu bar access and the active app’s focus.
- No unrelated Gezira features, package changes, automatic client configuration edits, install, version bump or release. Use test data and an ad hoc development bundle for verification.

## Review Focus

1. A call queued before disable, followed by an immediate re-enable, must never execute against the new connection. Task 8.
2. A task marked done by MCP must remain visible and recoverable after midnight, quit and relaunch. Task 4.
3. Calendar access revoked after an agenda was loaded must produce unavailable availability and zero event metadata. Task 3.
4. A client asking for focus during a paused countdown, held stopwatch or pending Pomodoro break must leave it intact. Task 5.
5. A local date that crosses a prayer-city midnight or a daylight-saving transition must preserve the Mac’s actual day and prayer instants. Task 3.

---

## Feature contract

The person asks their **AI app** to plan a day. The client reads `get_day`, chooses times around prayers and busy intervals, then submits scheduled tasks. The client decides when its work is finished and calls `show_alert`. YallaNotch neither runs a model nor watches prompts for completion.

The user chose direct writes. The following bounds and interface choices are proposed for review. They follow the [reference integration](https://github.com/Gamgom29/gezira/blob/v0.8.1/docs/GUIDE.md#reminders-and-ai) and YallaNotch’s existing timed tasks and Pomodoro limits.

| Tool | Exact arguments | Successful result, expressed as JSON fields |
|---|---|---|
| `get_day` | `date?` as `YYYY-MM-DD`, defaults to today | `date`, `timeZone`, `prayerCity`, `prayerTimeZone`, `prayers`, `tasks`, `busy`, `focus` as defined in Task 3 |
| `add_tasks` | `tasks` array of 1–30 objects, each with `title`, `date`, `start` and `end` | `added` array of new UUID strings in input order |
| `set_task_done` | `id` UUID string and `done` Boolean | `id` and resulting `done`. Repeating the same state is harmless |
| `start_focus` | `minutes` integer, 5–120 inclusive | `minutes` and `endsAt` with UTC offset |
| `stop_focus` | Empty object | `stopped: true` for an active MCP-started focus session, otherwise `stopped: false` |
| `show_alert` | `text`, one visible line of 1–60 Unicode scalars | `accepted: true` means queued. Delivery follows alert settings and expiry |

Use Gregorian dates and `HH:mm` on the Mac’s clock. Reject invalid or nonexistent times, unknown fields, empty batches, past task dates and client-supplied IDs on creation. An end earlier than the start means tomorrow, equal endpoints are ambiguous and rejected. Do not silently move tasks to a different date. Use the existing 200-character title limit and a single, atomic save per batch.

**Privacy and consent.** A local socket allows processes under the same macOS account to request these actions while enabled. A client name cannot authenticate a user or app. Explain that task titles, prayer city and times, busy intervals and focus state may reach the client’s AI provider. Calendar titles, notes, participants, identifiers and locations never leave YallaNotch. Turning off MCP blocks new and pending requests and removes pending AI alerts. Already saved tasks and an active timer remain under the user’s control. Disabling cannot recall information already returned.

**Why this design.** A command-line helper fits clients that start local servers. Forwarding to the running app preserves its drafts, timers, alert queue and save rules. A standalone helper editing JSON could overwrite unsaved state. An HTTP server would introduce a network listener. Asking for confirmation on every write was considered and the user chose direct changes. The proposed safeguards retain AI-completed tasks and limit `stop_focus` to focus started through this integration.

**Protocol references.** Implement the [stdio binding](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/stdio), [version negotiation](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning), [discovery](https://modelcontextprotocol.io/specification/2026-07-28/server/discover), [tools](https://modelcontextprotocol.io/specification/2026-07-28/server/tools) and [2025-11-25 initialization](https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle). Use the documented [Claude Code command](https://code.claude.com/docs/en/mcp) and [Claude Desktop configuration](https://modelcontextprotocol.io/docs/develop/connect-local-servers).

## File map and build order

Paths below use `Core/` for `Sources/NotchCore/`, `App/` for `Sources/NotchApp/` and `Tests/` for `Tests/NotchCoreTests/`. Actual commit commands use full paths. Files ending in `Tests.swift` exercise the corresponding production unit.

| Task | Create | Modify and responsibility |
|---|---|---|
| 1 | `Core/MCP/MCPTools.swift`, `Tests/MCP/MCPToolsTests.swift` | Closed tool catalog, input decoding, typed operations and wire replies |
| 2 | `Core/MCP/MCPSession.swift`, `MCPFraming.swift` beside it, `Tests/MCP/MCPSessionTests.swift` | Two protocol versions and bounded stdio messages |
| 3 | `Core/MCP/MCPDay.swift`, `Tests/MCP/MCPDayTests.swift` | `App/Modules/Calendar/CalendarModule.swift` supplies permission-checked availability |
| 4 | `Tests/Tasks/MCPTaskTests.swift` | `Core/Tasks/{TaskItem,TaskStore,TaskPlan}.swift` and `App/Modules/Tasks/TasksModule.swift` own task persistence and retention |
| 5 | `Tests/Timer/MCPFocusTests.swift` | `Core/Timer/TimerEngine.swift` and `App/Modules/Timer/TimerModule.swift` own one-off focus |
| 6 | `Core/MCP/MCPAlert.swift` | `Core/Shell/AlertQueue.swift`, `Tests/Shell/AlertKindTests.swift`, both Settings string tables |
| 7 | `Core/MCP/{MCPSocket,MCPStdio}.swift`, `Tests/MCP/MCPSocketTests.swift` | `App/App/main.swift` routes helper mode before AppKit |
| 8 | `Core/MCP/MCPConnection.swift`, `App/MCP/MCPActions.swift`, `Tests/MCP/MCPConnectionTests.swift` | `Core/Settings/AppSettings.swift`, `App/App/AppModel.swift` own consent and routing |
| 9 | `Core/MCP/MCPSetup.swift`, `App/Settings/ConnectionsPane.swift`, `Tests/MCP/MCPSetupTests.swift` | `App/Settings/{SettingsView,SettingsWindow}.swift`, `App/App/AppModel.swift`, `App/Snapshots/SettingsSnapshots.swift` and localized copy |
| 10 | `scripts/check-mcp.py` | `README.md` documents the verified connection and recovery steps |

Tasks 1–2 define the wire contract. Tasks 3–6 implement the actions. Task 7 connects processes. Task 8 joins these parts. Tasks 9–10 expose and verify the workflow. Each checkbox is an execution step, still pending.

### Task 1: Allowlist and validate the six tools

**Files:** Create `Sources/NotchCore/MCP/MCPTools.swift` and `Tests/NotchCoreTests/MCP/MCPToolsTests.swift`.

**Interfaces:** Consume `TaskDay`, `ClockTime.init?(hour:minute:)`, `TaskDraft.cleaned(_:)` and `PomodoroSetting.focus.range`. Produce public `MCPTools.names: [String]`, `MCPTools.schemas() throws -> Data` (JSON array), `MCPTools.decode(name: String, arguments: Data) throws -> MCPCommand`, and `MCPReply.json<T: Encodable>(_ value: T) throws -> MCPReply`. Use these types throughout the plan, public and `Sendable`, with `Equatable` for tests.

```swift
struct MCPNewTask { let title: String, day: TaskDay, start: ClockTime, end: ClockTime }
enum MCPCommand {
    case day(TaskDay?), add([MCPNewTask]), completion(UUID, Bool)
    case start(Int), stop, alert(String)
}
enum MCPRequest: Codable { case list, call(name: String, arguments: Data) }
enum MCPReply: Codable { case success(Data), failure(MCPFailure) }
enum MCPFailure: String, Error, Codable {
    case unknownTool, invalidInput, unavailable, missingTask, editing, saveFailed
    case timerBusy, alertsOff, tooLarge, outcomeUnknown
}
```

- [ ] **1.1** Write the catalog tests. Add table cases for 0/1/30/31 tasks, 200/201 characters, 60/61 alert scalars, `5` and `120` minutes, an invalid leap date, `24:00`, equal endpoints and an injected `id`. Assert schema names, required fields and bounds match decoding.

```swift
@Test func onlyExplicitToolsAndTypes() throws {
    #expect(MCPTools.names == ["get_day","add_tasks","set_task_done","start_focus","stop_focus","show_alert"])
    #expect(try MCPTools.decode(name: "start_focus", arguments: Data(#"{"minutes":25}"#.utf8)) == .start(25))
    for name in ["delete_task", "run_command", "get_notes", "stop_session"] {
        #expect(throws: MCPFailure.unknownTool) { try MCPTools.decode(name: name, arguments: Data("{}".utf8)) }
    }
    for bad in [#"{"minutes":true}"#, #"{"minutes":121}"#, #"{"minutes":5,"delete":true}"#] {
        #expect(throws: MCPFailure.invalidInput) { try MCPTools.decode(name: "start_focus", arguments: Data(bad.utf8)) }
    }
}
```

- [ ] **1.2** Run `swift test --filter MCPToolsTests`. Expect missing `MCPTools`.
- [ ] **1.3** Implement the interfaces in `MCPTools.swift`. Keep schemas and decoding together. Require JSON objects with `additionalProperties: false`, including nested items. Check types before numeric coercion. Reject control characters, multiline or blank text and overlong inputs before trimming. Validate calendar dates by round trip. Leave date-relative checks to the live app. Use stable English tool identifiers. Encode successful payloads as UTF-8 JSON.
- [ ] **1.4** Run `swift test --filter MCPToolsTests`. Expect all cases passing.
- [ ] **1.5** Commit.

```bash
git add Sources/NotchCore/MCP/MCPTools.swift Tests/NotchCoreTests/MCP/MCPToolsTests.swift
git commit -m "Define and validate six YallaNotch MCP tools"
```

### Task 2: MCP request handling and bounded messages

**Files:** Create `Sources/NotchCore/MCP/MCPSession.swift`, `Sources/NotchCore/MCP/MCPFraming.swift` and `Tests/NotchCoreTests/MCP/MCPSessionTests.swift`.

**Interfaces:** Consume Task 1’s `MCPRequest` and `MCPReply`. Produce actor `MCPSession.init(version: String, send: @escaping @Sendable (MCPRequest) async -> MCPReply)`, `handle(_ line: Data) async -> Data?` and `MCPFraming.init(limit: Int)` with `mutating func feed(_ chunk: Data) throws -> [Data]`. Return individual lines without the delimiter.

- [ ] **2.1** Write tests using the following exchange. Add `modernDiscoveryAndDirectCall` using the [discovery request](https://modelcontextprotocol.io/specification/2026-07-28/server/discover#request) and a direct `tools/call` with the same metadata on a fresh session. Assert `resultType == "complete"`, server identity and preserved string IDs. Add `cancelledCallHasNoReply` with a suspended send, cancellation by ID and a subsequent successful ping. Add `protocolErrorsAreDistinct` and `offlineCallsAreUnavailable` with the exact mappings from step 2.5.

```swift
@Test func legacyInitialization() async throws {
    let s = MCPSession(version: "test") { _ in .failure(.unavailable) }
    let initLine = #"{"jsonrpc":"2.0","id":7,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}"#
    let data = await s.handle(Data(initLine.utf8))
    let reply = try JSONSerialization.jsonObject(with: #require(data)) as? [String: Any]
    #expect(reply?["id"] as? Int == 7)
    #expect((reply?["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-11-25")
    let note = #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#
    #expect(await s.handle(Data(note.utf8)) == nil)
}
@Test func splitReadsAndOverflow() throws {
    var f = MCPFraming(limit: 4)
    #expect(try f.feed(Data("a".utf8)).isEmpty)
    #expect(try f.feed(Data("b\ncd\n".utf8)) == [Data("ab".utf8), Data("cd".utf8)])
    #expect(throws: MCPFailure.tooLarge) { try f.feed(Data("12345".utf8)) }
}
```

- [ ] **2.2** Run `swift test --filter MCPSessionTests`. Expect missing session and framer.
- [ ] **2.3** Implement `MCPFraming.feed` over bytes. Enforce 64 KiB per stdin request and 1 MiB per encoded socket frame or stdout reply. Split on LF, tolerate CRLF and split UTF-8. End an oversized stream deterministically without forwarding it.
- [ ] **2.4** Implement `MCPSession.handle`. Support `2025-11-25` initialization, initialized notification and ping, plus `2026-07-28` per-request metadata, `server/discover` and direct tool calls. Advertise only `tools: {}`. Echo string/integer IDs, never answer notifications, never run tools for missing IDs. Suppress canceled replies and cancel work that has not committed. Serialize complete output lines. Preserve read order for initialization and cancellation while awaiting tool replies.
- [ ] **2.5** Implement error mapping to satisfy the error tests from step 2.1. Assert malformed JSON → `-32700`, bad envelope → `-32600`, unknown method → `-32601`, unknown tool → `-32602`, unsupported modern version → `-32022` with supported revisions. Map known-tool failures to `isError: true` with safe reason codes, successes to JSON text in `content`. When the bridge is unavailable, return an empty tool list and fail calls with `unavailable`. Wrap successful list payloads in the `tools` field. Put the stable failure code in the text content of a tool error. Include `resultType` only on modern results and follow the revision’s metadata requirements. Return no user data from discovery.
- [ ] **2.6** Run `swift test --filter MCPSessionTests`. Expect passing protocol and framing tests.
- [ ] **2.7** Commit.

```bash
git add Sources/NotchCore/MCP/{MCPSession,MCPFraming}.swift Tests/NotchCoreTests/MCP/MCPSessionTests.swift
git commit -m "Handle local MCP discovery, initialization and tool calls"
```

### Task 3: Read a day without exposing calendar details

**Files:** Create `Sources/NotchCore/MCP/MCPDay.swift` and `Tests/NotchCoreTests/MCP/MCPDayTests.swift`. Modify `Sources/NotchApp/Modules/Calendar/CalendarModule.swift`.

**Interfaces:** Consume `TaskDay.start(in:)`, `TaskItem.interval(in:)`, `PrayerCalculator.day(containing:)` and `TimerEngine.wholeSeconds(now:)`. Produce `public static MCPDay.window(_ day: TaskDay, in calendar: Calendar) throws -> DateInterval`, `public static MCPDay.busy(_ events: [CalendarEvent], permitted: Bool, window: DateInterval) -> [DateInterval]?` and `public static MCPDay.read(day: TaskDay, now: Date, calendar: Calendar, city: PrayerCity, method: PrayerMethod, asr: AsrRule, plan: TaskPlan, busy: [DateInterval]?, timer: TimerEngine) throws -> MCPDay`. `MCPDay` is `Encodable, Sendable`. Add `CalendarModule.mcpBusy(in window: DateInterval) -> [DateInterval]?`.

- [ ] **3.1** Write the three tests below, plus `calendarPayloadHasOnlyTimes`. Encode a day with one private appointment and assert its busy dictionary has exactly `start` and `end`, with neither sentinel string present in the JSON.

```swift
@Test func revokedSinceLoad() throws {
    let w = try MCPDay.window(taskDay(2026,12,22), in: taskUTC)
    let e = CalendarEvent(id: "private-id", title: "private-name", start: w.start, end: w.end,
        isAllDay: true, isDeclined: false, colour: .init(red: 0, green: 0, blue: 0))
    #expect(MCPDay.busy([e], permitted: false, window: w) == nil)
    #expect(MCPDay.busy([e], permitted: true, window: w) == [w])
    #expect(MCPDay.busy([], permitted: true, window: w) == [])
}
@Test func realDayLengths() throws {
    #expect(try MCPDay.window(taskDay(2026,3,29), in: taskLondon).duration == 23 * 3600)
    #expect(try MCPDay.window(taskDay(2026,10,25), in: taskLondon).duration == 25 * 3600)
}
@Test func cairoPrayersOnTheMacsDay() throws {
    let mac = taskZoned("America/Los_Angeles")
    let w = try MCPDay.window(taskDay(2026,12,22), in: mac)
    let result = try MCPDay.read(day: taskDay(2026,12,22), now: w.start, calendar: mac,
        city: .cairo, method: .egyptian, asr: .standard, plan: .init(items: []), busy: nil, timer: .init())
    let moments = try #require(result.prayers)
    #expect(moments.map(\.name) == ["dhuhr","asr","maghrib","isha","fajr","sunrise"])
    #expect(moments.allSatisfy { $0.at.hasPrefix("2026-12-22T") && $0.at.hasSuffix("-08:00") })
}
```

- [ ] **3.2** Run `swift test --filter MCPDayTests`. Expect missing `MCPDay`.
- [ ] **3.3** Implement `window` and `read` in `MCPDay.swift`. Use consecutive local day starts and half-open intervals. Calculate prayer schedules for intersecting city dates and their neighbors, deduplicate and sort instants inside the Mac day. Encode `prayerCity` as city ID, zones as IANA IDs, `prayers` as `[{name,at}]` including sunrise, `tasks` as overlapping `[{id,title,start,end,done}]`, `busy` as `[{start,end}]` and today’s active or paused focus as `{remainingSeconds,paused}`. Use offset-bearing ISO 8601 timestamps, including the next date for overnight task ends. Encode unavailable lists and absent focus as explicit JSON null. Keep an available empty calendar as `[]`.
- [ ] **3.4** Implement `busy` and `CalendarModule.mcpBusy`. Keep the actual fetched interval beside `events`, invalidate it while refreshing and when deactivating. Recheck `store.access == .granted` and full interval coverage. Otherwise return nil without a permission prompt. Clip non-declined events to the day, omit zero-length spans and merge overlaps. Return only times.
- [ ] **3.5** Run `swift test --filter 'MCPDayTests|AgendaBuilderTests'` and `swift build`. Expect passing tests and a successful app build.
- [ ] **3.6** Commit.

```bash
git add Sources/NotchCore/MCP/MCPDay.swift Sources/NotchApp/Modules/Calendar/CalendarModule.swift Tests/NotchCoreTests/MCP/MCPDayTests.swift
git commit -m "Expose a prayer-aware day and calendar availability without event details"
```

### Task 4: Save tasks directly without destructive side effects

**Files:** Modify `Sources/NotchCore/Tasks/TaskItem.swift`, `Sources/NotchCore/Tasks/TaskStore.swift`, `Sources/NotchCore/Tasks/TaskPlan.swift` and `Sources/NotchApp/Modules/Tasks/TasksModule.swift`. Create `Tests/NotchCoreTests/Tasks/MCPTaskTests.swift`.

**Interfaces:** Consume `MCPNewTask`, `TaskDraft.editing` and `SavedFile.save(_:)`. Produce `TaskStore.addFromMCP(_ rows: [MCPNewTask], now: Date, calendar: Calendar) throws -> [UUID]` and `TaskStore.completeFromMCP(id: UUID, done: Bool) throws`, both public mutating methods. Expose `TasksModule.addFromMCP(_ rows: [MCPNewTask]) throws -> [UUID]` and `TasksModule.completeFromMCP(id: UUID, done: Bool) throws`.

- [ ] **4.1** Add these tests plus `failedSaveChangesNothing` using the unwritable-parent fixture from `TaskStoreTests.saysWhenAChangeCouldNotBeSaved`. Expect `.saveFailed`, unchanged in-memory plan and no partial write. In `manualCompletionKeepsExistingCleanup` verify that legacy JSON loads and a user-completed task still expires.

```swift
@Test func mcpCompletionSurvivesRolloverAndReload() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    var store = TaskStore(file: url)
    let t = makeTask("اتصال", day: 22, from: (10,0), to: (11,0))
    store.put(t)
    try store.completeFromMCP(id: t.id, done: true)
    try store.completeFromMCP(id: t.id, done: true)
    store.dropOldDone(now: cairoAt(23,1), calendar: taskCairo)
    var reopened = TaskStore(file: url)
    reopened.load(now: cairoAt(23,1), calendar: taskCairo)
    #expect(reopened.plan.earlier(at: cairoAt(23,1), calendar: taskCairo).map(\.id) == [t.id])
    #expect(reopened.plan.items.first?.isDone == true)
    try reopened.completeFromMCP(id: t.id, done: false)
    #expect(reopened.plan.items.first?.isDone == false)
}
@Test func oneBadDateRejectsWholeBatch() {
    let rows = [22,21].map { MCPNewTask(title: "A", day: taskDay(2026,12,$0),
        start: taskClock(14,0), end: taskClock(15,0)) }
    var store = TaskStore(file: nil)
    #expect(throws: MCPFailure.invalidInput) { try store.addFromMCP(rows, now: cairoAt(22,9), calendar: taskCairo) }
    #expect(store.plan.items.isEmpty)
}
```

- [ ] **4.2** Run `swift test --filter MCPTaskTests`. Expect missing store methods.
- [ ] **4.3** Implement both store methods in `TaskStore.swift`. Validate the entire batch against one clock snapshot. Compare resolved wall times with submitted fields to reject skipped times. Use the app’s first occurrence for repeated hours. Generate fresh UUIDs, append to a candidate plan, save once, publish only on success. Track whether the initializer received a file URL, since `SavedFile` otherwise accepts a no-op save. Reject missing destinations or unreadable storage as `saveFailed` after input validation. For completion require an existing ID, return `missingTask` otherwise. Never call generic upsert with an externally supplied task. Preserve pending undo entries.
- [ ] **4.4** Add optional `TaskItem.completedByMCP: Bool?` with nil for old data. Set it only for an actual MCP transition to done, clear it on reopening or manual completion. Amend `TaskPlan.withoutOldDone` and `earlier` so protected completions stay visible in Earlier after reload. Keep active overnight tasks in Today. No separate archive, no retention changes for manual tasks.
- [ ] **4.5** Implement module methods in `TasksModule.swift`. Reject completion on the actively edited ID with `editing`. Preserve the draft, current tab, keyboard and undo history. After a successful write call `retractStale()` and `schedule(clock())` as the existing change path does. Leave day rollover and cleanup to the normal lifecycle. The current `change(_:)` calls `refresh()` before writing and cannot propagate errors, so do not invoke it unchanged.
- [ ] **4.6** Run `swift test --filter 'MCPTaskTests|TaskStoreTests|TaskPlanTests|TaskDraftTests'` and `swift build`. Expect passing tests and build.
- [ ] **4.7** Commit.

```bash
git add Sources/NotchCore/Tasks/{TaskItem,TaskStore,TaskPlan}.swift Sources/NotchApp/Modules/Tasks/TasksModule.swift Tests/NotchCoreTests/Tasks/MCPTaskTests.swift
git commit -m "Save MCP task batches atomically and keep completed tasks recoverable"
```

### Task 5: Run one focus session without resetting another timer

**Files:** Modify `Sources/NotchCore/Timer/TimerEngine.swift` and `Sources/NotchApp/Modules/Timer/TimerModule.swift`. Create `Tests/NotchCoreTests/Timer/MCPFocusTests.swift`.

**Interfaces:** Consume `TimerModule.perform(_:)` and `TimerEngine.tick(now:)`. Produce public mutating `TimerEngine.startMCPFocus(minutes: Int, now: Date) throws -> Date` and `stopMCPFocus() -> Bool`, plus `TimerModule.startMCPFocus(minutes: Int) throws -> Date` and `stopMCPFocus() -> Bool`.

- [ ] **5.1** Write tests for a one-off duration and the three protected states. Add `manualFocusCannotBeStopped` and `finishesOnceAfterSleep` asserting false for manual stop, one focus finish on late tick and zero events on the second tick.

```swift
@Test func restoresWithoutChangingPreference() throws {
    let now = cairoAt(22,9)
    var e = TimerEngine()
    #expect(try e.startMCPFocus(minutes: 40, now: now) == now.addingTimeInterval(2400))
    #expect(e.session == .focus && e.length == 2400 && e.pomodoro.focusSeconds == 1500)
    var copy = try JSONDecoder().decode(TimerEngine.self, from: JSONEncoder().encode(e))
    #expect(copy.stopMCPFocus())
    #expect(!copy.stopMCPFocus())
    #expect(copy.length == 1500 && copy.status == .idle)
}
@Test func refusesToDisplaceUserWork() {
    let now = cairoAt(22,9)
    for mode in [TimerMode.countdown(seconds: 120), .stopwatch, .pomodoro(.init())] {
        var e = TimerEngine()
        e.select(mode)
        if e.session == .focus { e.skip() } else { e.start(now: now); e.pause(now: now) }
        let before = e
        #expect(throws: MCPFailure.timerBusy) { try e.startMCPFocus(minutes: 25, now: now) }
        #expect(!e.stopMCPFocus())
        #expect(e == before)
    }
}
```

- [ ] **5.2** Run `swift test --filter MCPFocusTests`. Expect missing focus methods.
- [ ] **5.3** Implement in `TimerEngine.swift`. Require idle status and a pending focus phase. Check on a copy before selecting Pomodoro, including when another mode hides a break. Store an optional `mcpFocusSeconds: Int?` override used by `length` only for this focus. Add it to coding keys, decode optionally and validate ownership, phase and range in `isValid`. Clear it on reset, skip or finish, preserving the original duration, cycle progression, daily goal and history. Stop only a running or paused focus with this override.
- [ ] **5.4** Wrap both operations in `TimerModule.perform`, which ticks first, saves and reschedules. Capture the throwing result in `Result<Date, Error>` inside the nonthrowing closure and propagate it afterward.
- [ ] **5.5** Run `swift test --filter 'MCPFocusTests|TimerPomodoroTests|TimerStoreTests'` and `swift build`. Expect passing tests and build.
- [ ] **5.6** Commit.

```bash
git add Sources/NotchCore/Timer/TimerEngine.swift Sources/NotchApp/Modules/Timer/TimerModule.swift Tests/NotchCoreTests/Timer/MCPFocusTests.swift
git commit -m "Run one-off MCP focus sessions through the timer engine"
```

### Task 6: Display AI messages in the existing notch queue

**Files:** Create `Sources/NotchCore/MCP/MCPAlert.swift`. Modify `Sources/NotchCore/Shell/AlertQueue.swift`, `Tests/NotchCoreTests/Shell/AlertKindTests.swift` and `Resources/{en,ar}.lproj/Settings.strings`.

**Interfaces:** Consume `NotchAlert.init` and `AlertQueue.drop(_:now:)`. Produce `AlertKind.aiMessage` and `public static MCPAlert.make(text: String, now: Date, enabled: Bool) throws -> NotchAlert`.

- [ ] **6.1** Add `(.aiMessage, 5, 10)` to `eachKindHasItsTimes`. Write the following test in `AlertKindTests`.

```swift
@Test func aiAlertRespectsThePanelAndSwitch() throws {
    let a = try MCPAlert.make(text: "اكتمل البناء", now: start, enabled: true)
    #expect(a.kind == .aiMessage && !a.takesClickInOpenPanel && a.tab == nil)
    #expect(throws: MCPFailure.alertsOff) { try MCPAlert.make(text: "Done", now: start, enabled: false) }
    var q = AlertQueue()
    q.enqueue(alert(.prayerTime), now: start)
    q.enqueue(a, now: start)
    #expect(q.drop([.aiMessage], now: start) == [.aiMessage])
    #expect(q.current?.kind == .prayerTime)
}
```

- [ ] **6.2** Run `swift test --filter AlertKindTests`. Expect missing `aiMessage`.
- [ ] **6.3** Implement the new kind and factory. Use `sparkles`, a fixed `AI` attribution, neutral tint and plain text with no action, sound or tab switch. Follow normal same-kind coalescing. Supply `alert.aiMessage` and `alert.aiMessage.detail` for the automatic Activities row in English and Arabic. Explain that this switch controls alerts only.
- [ ] **6.4** Run `swift test --filter 'AlertKindTests|AlertAnnouncerTests|OpenPanelAlertTests'` and `scripts/check-strings.sh`. Expect passing tests and `check-strings: OK`.
- [ ] **6.5** Commit.

```bash
git add Sources/NotchCore/{MCP/MCPAlert,Shell/AlertQueue}.swift Tests/NotchCoreTests/Shell/AlertKindTests.swift Resources/{en,ar}.lproj/Settings.strings
git commit -m "Route AI messages through the localized notch alert queue"
```

### Task 7: Connect the headless helper to the running app

**Files:** Create `Sources/NotchCore/MCP/MCPSocket.swift`, `Sources/NotchCore/MCP/MCPStdio.swift` and `Tests/NotchCoreTests/MCP/MCPSocketTests.swift`. Modify `Sources/NotchApp/App/main.swift`.

**Interfaces:** Consume `MCPSession`, `MCPFraming` and Task 1’s wire enums. Produce `public typealias MCPHandler = @Sendable (MCPRequest) async -> MCPReply`, `public final class MCPSocket: Sendable` with `init(url: URL)`, `static func endpoint(bundleID: String) throws -> URL`, `func start(_ handler: @escaping MCPHandler) throws`, `func stop()` and `func send(_ request: MCPRequest) async -> MCPReply`. Produce `public static MCPStdio.run(bundle: Bundle) -> Never`.

- [ ] **7.1** Write the real socket round trip. Add `lostReplyIsNotReplayed` from step 7.4, `existingPathIsPreserved` using a regular file and a symlink, `secondListenerCannotTakeOver`, `wrongPeerRejected` using an injected UID check, and `oversizedOrStalledPeerCannotBlockNextRequest`. Assert rejection with no callback, original paths intact and the next legitimate request succeeding.

```swift
@Test func privateRoundTripAndStop() async throws {
    let dir = URL(fileURLWithPath: "/tmp/yn-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
        attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appending(path: "mcp.sock")
    let server = MCPSocket(url: url), client = MCPSocket(url: url)
    try server.start { _ in .success(Data("[]".utf8)) }
    defer { server.stop() }
    let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
    #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    #expect(await client.send(.list) == .success(Data("[]".utf8)))
    server.stop()
    #expect(await client.send(.list) == .failure(.unavailable))
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
```

- [ ] **7.2** Run `swift test --filter MCPSocketTests`. Expect missing socket type.
- [ ] **7.3** Implement `MCPSocket` over Darwin `AF_UNIX` stream sockets. Resolve the same short per-user temporary root via `confstr(_CS_DARWIN_USER_TEMP_DIR)` in both processes. Use separate `yn` and `yn-dev` directories based on the two existing bundle IDs. Reject unknown IDs and paths that cannot fit `sun_path`. Only the app may create the owner-only directory (0700) and socket (0600). Check ownership, file type, no symlinks and matching effective UID via `getpeereid` on both ends. Reclaim only a verified, stale, owned socket after connection refusal. Preserve live listeners and unrelated files.
- [ ] **7.4** Implement one newline-framed Codable request/reply per connection on bounded background queues. Use eight concurrent peers at most, a five-second I/O deadline, partial read/write handling, `SO_NOSIGPIPE` and synchronized descriptor ownership. Stop closes listeners and peers and unlinks only the socket inode it bound. Never retry a write after an ambiguous disconnect. If a mutating call may have reached the app but its reply is lost, return `outcomeUnknown` and tell the client to check state before retrying. Use `lostReplyIsNotReplayed` with a fixture that records one call and closes before replying. Assert the error and a single dispatch.
- [ ] **7.5** Route `--mcp` to `MCPStdio.run(bundle: .main)` before `NSApplication.shared`, demo flags or the single-instance check. Use `CFBundleShortVersionString` for the server version. Parse stdin on a dedicated queue, forward calls through `send`, keep stdout exclusively for complete MCP lines and exit cleanly on EOF. Treat a missing socket as offline. The helper never creates a listener, opens windows, starts the app or reads its user data directly.
- [ ] **7.6** Run `swift test --filter 'MCPSocketTests|MCPSessionTests'` and `swift build`. Expect all cases passing with no leaked sockets or concurrency errors.
- [ ] **7.7** Commit.

```bash
git add Sources/NotchCore/MCP/{MCPSocket,MCPStdio}.swift Sources/NotchApp/App/main.swift Tests/NotchCoreTests/MCP/MCPSocketTests.swift
git commit -m "Connect the stdio helper over a user-private local socket"
```

### Task 8: Make consent authoritative in the running app

**Files:** Create `Sources/NotchCore/MCP/MCPConnection.swift`, `Sources/NotchApp/MCP/MCPActions.swift` and `Tests/NotchCoreTests/MCP/MCPConnectionTests.swift`. Modify `Sources/NotchCore/Settings/AppSettings.swift` and `Sources/NotchApp/App/AppModel.swift`.

**Interfaces:** Consume Tasks 1 and 3–7. Produce `AppSettings.mcpEnabled: Bool` and `@MainActor @Observable public final class MCPConnection` with `init(settings: AppSettings, listen: @escaping (@escaping MCPHandler) throws -> Void, close: @escaping () -> Void, perform: @escaping (MCPCommand) throws -> MCPReply, clearAlerts: @escaping () -> Void)`. Expose `start()`, `setEnabled(_ on: Bool)`, `stop()` and read-only `status: MCPStatus` (`.off`, `.ready`, `.failed`). In the app produce `MCPActions.init(host: ModuleHost, displays: DisplayCoordinator)`, `perform(_ command: MCPCommand) throws -> MCPReply` and `clearAlerts()`.

- [ ] **8.1** Write the stale callback test. Add `failedBindStaysOff`, `relaunchRestoresOnlyExplicitConsent` and `malformedRequestNeverReachesActions`. Assert no listener on missing, numeric or string defaults, a failed bind clears consent, quit preserves enabled preference but invalidates pending work, and denied operations call no module.

```swift
@MainActor @Test func revokedHandlersNeverRegainAccess() async throws {
    let key = "mcp-tests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: key))
    defer { defaults.removePersistentDomain(forName: key) }
    let prefs = AppSettings(defaults: defaults)
    var handlers: [MCPHandler] = []
    var calls = 0
    let c = MCPConnection(settings: prefs, listen: { handlers.append($0) }, close: {},
        perform: { _ in calls += 1; return .success(Data("{}".utf8)) }, clearAlerts: {})
    c.start()
    #expect(handlers.isEmpty && !prefs.mcpEnabled)
    c.setEnabled(true)
    let old = try #require(handlers.first)
    c.setEnabled(false)
    c.setEnabled(true)
    let req = MCPRequest.call(name: "start_focus", arguments: Data(#"{"minutes":25}"#.utf8))
    #expect(await old(req) == .failure(.unavailable))
    #expect(calls == 0)
    let live = try #require(handlers.last)
    #expect(await live(req) == .success(Data("{}".utf8)))
    #expect(calls == 1)
    c.stop()
    #expect(await live(req) == .failure(.unavailable))
}
```

- [ ] **8.2** Run `swift test --filter MCPConnectionTests`. Expect missing connection types.
- [ ] **8.3** Implement `settings.mcpEnabled` in `AppSettings.swift`. Read only a persisted Boolean true from the injected defaults, distinguish a CFBoolean from an NSNumber and default to false without writing. Restrict writes to the core connection. Keep listener state transient.
- [ ] **8.4** Implement `MCPConnection`. Each start captures a new generation in a weak handler. Invalidate it synchronously before closing sockets on disable or quit. Immediately before listing or executing on the main actor, require live generation, opt-in, ready state and an uncanceled request. For `.list` return `.success(try MCPTools.schemas())`. For `.call` validate at this boundary via `MCPTools.decode`, regardless of what the helper checked. No suspension between the final check and mutation. Map typed failures to safe replies. On disable, clear AI alerts only.
- [ ] **8.5** Implement `MCPActions` over the installed `TasksModule`, `TimerModule`, `CalendarModule`, `host.settings` and `DisplayCoordinator`. Use weak references back to app owners. Switch exhaustively on `MCPCommand`, returning `MCPReply.json` with the contract keys. Read the clock, zone and prayer settings at call time. Never instantiate another store. For alerts check `settings.isOn(.aiMessage)`, post through `displays.post` and remember the last AI alert ID for `displays.retract` on disable. Same-kind coalescing leaves at most one. Missing modules fail closed.
- [ ] **8.6** In `AppModel.swift` own and wire one connection, resolve the socket endpoint only when enabled, call `start()` after modules and displays start and `stop()` before either stops. A failed endpoint or bind must leave normal app launch working.
- [ ] **8.7** Run `swift test --filter 'MCPConnectionTests|AppSettingsTests'` and `swift build`. Expect passing tests and build.
- [ ] **8.8** Commit.

```bash
git add Sources/NotchCore/{MCP/MCPConnection,Settings/AppSettings}.swift Sources/NotchApp/{MCP/MCPActions,App/AppModel}.swift Tests/NotchCoreTests/MCP/MCPConnectionTests.swift
git commit -m "Gate every MCP operation on current consent and live app state"
```

### Task 9: Add Connections / الربط and copyable client setup

**Files:** Create `Sources/NotchCore/MCP/MCPSetup.swift`, `Sources/NotchApp/Settings/ConnectionsPane.swift` and `Tests/NotchCoreTests/MCP/MCPSetupTests.swift`. Modify `Sources/NotchApp/App/AppModel.swift`, `Sources/NotchApp/Settings/SettingsView.swift`, `Sources/NotchApp/Settings/SettingsWindow.swift`, `Sources/NotchApp/Snapshots/SettingsSnapshots.swift` and `Resources/{en,ar}.lproj/Settings.strings`.

**Interfaces:** Consume `MCPConnection.status` and `setEnabled(_:)`. Produce `public struct MCPSetup` with `init(executable: URL) throws`, `let claudeCode: String` and `let desktopJSON: String`. Pass one connection through `SettingsWindow` and `SettingsView` into `ConnectionsPane(connection: MCPConnection, l10n: L10n)`.

- [ ] **9.1** Write the exact setup test. Add `quotesPathsLiterally` for an absolute path containing spaces, an apostrophe, a dollar sign and Arabic. Assert JSON round-trips as one executable path and the command contains the POSIX-escaped path as one argument. Never run the generated command in tests.

```swift
@Test func givesClientsOnlyTheHeadlessCommand() throws {
    let path = "/Applications/YallaNotch.app/Contents/MacOS/YallaNotch"
    let s = try MCPSetup(executable: URL(fileURLWithPath: path))
    #expect(s.claudeCode == "claude mcp add --transport stdio --scope user yallanotch -- '\(path)' --mcp")
    let root = try JSONSerialization.jsonObject(with: Data(s.desktopJSON.utf8)) as? [String: Any]
    let servers = root?["mcpServers"] as? [String: [String: Any]]
    #expect(servers?["yallanotch"]?["command"] as? String == path)
    #expect(servers?["yallanotch"]?["args"] as? [String] == ["--mcp"])
}
```

- [ ] **9.2** Run `swift test --filter MCPSetupTests`. Expect missing `MCPSetup`.
- [ ] **9.3** Implement `MCPSetup` from the actual `Bundle.main.executableURL`. Reject missing or non-file URLs, line breaks and invalid paths. Quote the executable for the shell and encode Desktop JSON with Foundation. No credentials or environment overrides. Use the same JSON for other stdio clients.
- [ ] **9.4** Add `SettingsPane.connections` before About. Build a grouped form with the toggle, off/ready/failed state, short privacy explanation, retry and two explicit Copy buttons when ready. Show the six capabilities, direct-write and no-delete guarantees and same-account access. Mention how to merge only the `yallanotch` entry and restart the client. Present commands left-to-right in both languages. Never automatically run a command or rewrite another app’s settings.
- [ ] **9.5** Add `pane.connections` and all `mcp.*` strings to both Settings tables. Wire the existing connection into the settings window. At 520 × 460 verify the six segment titles fit, using localized intrinsic width if needed. Use isolated fake listeners with `BlankDefaults` and synthetic executable paths for `connections-off`, `connections-ready` and `connections-failed` snapshots. Never bind a real socket in snapshots.
- [ ] **9.6** Run `swift test --filter MCPSetupTests`, `swift build` and `scripts/check-strings.sh`. Expect green tests, successful build and matching localization keys.
- [ ] **9.7** Commit.

```bash
git add Sources/NotchCore/MCP/MCPSetup.swift Tests/NotchCoreTests/MCP/MCPSetupTests.swift
git add Sources/NotchApp/{App/AppModel,Settings/ConnectionsPane,Settings/SettingsView,Settings/SettingsWindow,Snapshots/SettingsSnapshots}.swift Resources/{en,ar}.lproj/Settings.strings
git commit -m "Offer opt-in MCP setup for Claude Code and Desktop in both languages"
```

### Task 10: Prove the installed-client workflow against a development bundle

**Files:** Create `scripts/check-mcp.py`. Modify `README.md`. No installed applications or user configuration are changed by this script.

**Interfaces:** Consume the bundled `YallaNotch --mcp` executable. Produce `python3 scripts/check-mcp.py --app PATH --mode off|on`. Only accept a verified `com.mostafaghonem.yallanotch.dev` bundle. Add `--self-test` for offline tests of the guard and parser. Run the live steps in a disposable macOS test account with no real calendars or task data. The on check creates a sample task and deliberately leaves it for the retention check.

- [ ] **10.1** Write `test_off`, `test_on` and `test_revocation` as Python standard-library subprocess checks, using this assertion sequence. Define `call(name, args)` to unwrap the JSON in the first text content block, `failure(name, args)` to assert `isError` and return the reason code, and `names()` to list tool names. Compute `tomorrow` on the Mac’s local Gregorian clock. Run the write sequence only once.

```python
# test_off
assert names() == []
assert failure("get_day", {}) == "unavailable"

# test_on
assert names() == ["get_day", "add_tasks", "set_task_done", "start_focus", "stop_focus", "show_alert"]
assert call("get_day", {})["busy"] is None  # Calendar permission untouched
row = dict(title="MCP تجربة", date=tomorrow, start="10:00", end="10:30")
task_id, = call("add_tasks", {"tasks": [row]})["added"]
assert call("set_task_done", {"id": task_id, "done": True})["done"] is True
assert any(t["id"] == task_id and t["done"] for t in call("get_day", {"date": tomorrow})["tasks"])
assert call("start_focus", {"minutes": 25})["minutes"] == 25
assert call("stop_focus", {})["stopped"] is True
assert call("show_alert", {"text": "Build finished"})["accepted"] is True

# test_revocation, same helper process after the tester turns MCP off
assert failure("add_tasks", {"tasks": [row]}) == "unavailable"
assert names() == []
```

- [ ] **10.2** Write `test_rejects_production_bundle` and `test_rejects_invalid_signature` with temporary plists and a mocked signature check. Assert no helper or GUI is launched on rejection. Run `python3 scripts/check-mcp.py --self-test` against the guard stub. Expect failing guard assertions. Never point the harness at an installed app.
- [ ] **10.3** Require a bundle inside the test account’s temporary directory, read its Info.plist, check the exact development identifier and verify its code signature before launch. Run `python3 scripts/check-mcp.py --self-test` again and expect passing guard tests. Implement the transport harness with `subprocess.Popen` and argument arrays, no shell. Run a legacy handshake and a modern discovery/list probe, check request IDs and every stdout line, enforce a ten-second deadline per reply, close stdin and verify clean exit. In on mode pause after the alert to let the tester disable MCP before `test_revocation`. Share the task row fixture between both checks. Never alter defaults or client configuration. Print only case names and status.
- [ ] **10.4** From the repository root in that test account, run the following in one terminal. Expect the full tests to pass, `check-strings: OK`, a valid signature, rendered snapshots and `test_off PASS` with no GUI launch from the helper.

```bash
swift test
scripts/check-strings.sh
work="$(mktemp -d)"
app="$work/YallaNotch.app"
NOTCH_ADHOC=1 NOTCH_APP="$app" scripts/bundle.sh debug
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/YallaNotch" --snapshots "$work/shots"
python3 scripts/check-mcp.py --app "$app" --mode off
```

- [ ] **10.5** Run `open "$app"`, confirm the switch is off and repeat the off check with the app running. Enable Connections and run `python3 scripts/check-mcp.py --app "$app" --mode on`. Expect `test_on PASS`, the task in Tasks, a visible AI alert and `test_revocation PASS` after disabling. Reopen the app, verify off persists and the task remains. Confirm no Calendar prompt or second panel.
- [ ] **10.6** Inspect the Connections snapshots in Arabic and English, in light and dark. With the development app enabled, test a second alert during typing and a denied completion on the edited task. Confirm no lost letters or changed tab, one VoiceOver announcement, no click interception, and no remaining AI alert after disable. Check Reduce Motion and Increase Contrast. Record any untested conditions.
- [ ] **10.7** Document setup and removal in `README.md`. Show the production path and CLI command from Task 9, merging the single entry into `~/Library/Application Support/Claude/claude_desktop_config.json`, a full client restart, and re-copying after moving the app. Include the three original example prompts, direct changes, retention, calendar redaction, local-user trust, client-provider disclosure, and recovery for disabled, closed, busy and uncertain-write states. Disconnect by switching MCP off and removing just this server in the client. If authorized test profiles of Claude Code and Desktop are available, verify both discover the tools. Report simulated and real client checks separately.
- [ ] **10.8** Run `git diff --check`, expect no whitespace errors, then commit only the script and user guide.

```bash
git add scripts/check-mcp.py README.md
git commit -m "Verify the bundled MCP workflow and document client setup"
```

## Completion criteria

The feature is complete when the three example requests work through the local helper, all six tools respect the consent and no-delete boundaries, turning the integration off takes effect without relaunch, and existing YallaNotch tests and bilingual screens remain healthy. Review the full diff and report test results, real-client coverage and any outstanding limitations. Publishing a release is separate.
