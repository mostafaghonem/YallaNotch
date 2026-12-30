import Foundation
import Testing
@testable import NotchCore

struct MCPTaskTests {
    private let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    @Test func mcpCompletionSurvivesRolloverAndReload() throws {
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
        #expect(reopened.plan.items.first?.completedByMCP == nil)
    }

    @Test func oneBadDateRejectsWholeBatch() {
        let rows = [22,21].map { MCPNewTask(title: "A", day: taskDay(2026,12,$0),
            start: taskClock(14,0), end: taskClock(15,0)) }
        var store = TaskStore(file: nil)
        #expect(throws: MCPFailure.invalidInput) { try store.addFromMCP(rows, now: cairoAt(22,9), calendar: taskCairo) }
        #expect(store.plan.items.isEmpty)
    }

    @Test(arguments: [false, true])
    func inProgressMCPTasksDoNotDisplaceDueStarts(reopening: Bool) throws {
        defer { try? FileManager.default.removeItem(at: url) }
        var store = TaskStore(file: url)
        var announcer = TaskAnnouncer(after: cairoAt(22, 10, 42))
        store.put(makeTask("Due", day: 22, from: (10, 44), to: (11, 10)))
        let task = makeTask("Changed", day: 22, from: (10, 43), to: (11, 0), done: true)
        if reopening { store.put(task) }

        let before = store.plan
        let now = cairoAt(22, 10, 50)
        if reopening {
            try store.completeFromMCP(id: task.id, done: false)
        } else {
            let row = MCPNewTask(title: task.title, day: task.day, start: task.from, end: task.to)
            _ = try store.addFromMCP([row], now: now, calendar: taskCairo)
        }
        let changed = try #require(store.plan.items.first { $0.title == "Changed" })
        #expect(store.plan.state(of: changed, at: now, calendar: taskCairo) == .now)
        #expect(titles(announcer.due(before, now: now, calendar: taskCairo)) == ["Due"])
        #expect(announcer.due(store.plan, now: now + 1, calendar: taskCairo).isEmpty)
        #expect(store.plan.nextChange(after: now, calendar: taskCairo) == cairoAt(22, 11))
    }

    @Test func validBatchWithoutDestinationCannotSucceedInMemory() {
        var store = TaskStore(file: nil)
        let row = MCPNewTask(title: "A", day: taskDay(2026, 12, 22),
                             start: taskClock(14, 0), end: taskClock(15, 0))
        #expect(throws: MCPFailure.saveFailed) {
            try store.addFromMCP([row], now: cairoAt(22, 9), calendar: taskCairo)
        }
        #expect(store.plan.items.isEmpty)
    }

    @Test func failedSaveChangesNothing() throws {
        let original = Data("parent".utf8)
        try original.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        var store = TaskStore(file: url.appending(path: "tasks.json"))
        let task = makeTask("A", day: 22, from: (9, 0), to: (10, 0))
        store.put(task)
        let before = store.plan
        let row = MCPNewTask(title: "B", day: task.day, start: task.from, end: task.to)
        #expect(throws: MCPFailure.saveFailed) {
            try store.addFromMCP([row, row], now: cairoAt(22, 9), calendar: taskCairo)
        }
        #expect(throws: MCPFailure.saveFailed) { try store.completeFromMCP(id: task.id, done: true) }
        #expect(store.plan == before)
        #expect(try Data(contentsOf: url) == original)
    }

    @Test func manualCompletionKeepsExistingCleanup() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let id = UUID()
        let legacy = """
        {"items":[{"id":"\(id)","title":"A","day":{"year":2026,"month":12,"day":22},
        "from":{"hour":10,"minute":0},"to":{"hour":11,"minute":0},"isDone":false}]}
        """
        try Data(legacy.utf8).write(to: url)
        var store = TaskStore(file: url)
        store.load(now: cairoAt(22, 9), calendar: taskCairo)
        #expect(store.plan.items.first?.id == id)
        #expect(store.plan.items.first?.completedByMCP == nil)
        store.setDone(id, true)
        try store.completeFromMCP(id: id, done: true)
        store.dropOldDone(now: cairoAt(23, 1), calendar: taskCairo)
        #expect(store.plan.items.isEmpty)
    }

    @Test func batchKeepsOrderAndUndoAcrossOvernightTasks() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        var store = TaskStore(file: url)
        let old = makeTask("Old", day: 22, from: (9, 0), to: (10, 0))
        store.put(old)
        store.remove(old.id)
        let rows = ["A", "B"].map {
            MCPNewTask(title: $0, day: old.day, start: taskClock(23, 0), end: taskClock(2, 0))
        }
        let ids = try store.addFromMCP(rows, now: cairoAt(22, 9), calendar: taskCairo)
        #expect(Set(ids).count == 2)
        try store.completeFromMCP(id: ids[0], done: true)
        let now = cairoAt(23, 1)
        var reopened = TaskStore(file: url)
        reopened.load(now: now, calendar: taskCairo)
        #expect(titles(reopened.plan.items) == ["A", "B"])
        #expect(reopened.plan.today(at: now, calendar: taskCairo).map(\.id) == ids)
        #expect(reopened.plan.earlier(at: now, calendar: taskCairo).isEmpty)
        #expect(reopened.plan.earlier(at: cairoAt(23, 2), calendar: taskCairo).map(\.id) == ids)
        store.undo()
        #expect(titles(store.plan.items) == ["Old", "A", "B"])
    }

    @Test func skippedTimesAreRejectedAtEitherEndpoint() {
        var store = TaskStore(file: nil)
        let now = taskMoment(taskLondon, 2026, 3, 28)
        let start = MCPNewTask(title: "A", day: taskDay(2026, 3, 29),
                               start: taskClock(1, 30), end: taskClock(3, 0))
        let end = MCPNewTask(title: "B", day: taskDay(2026, 3, 28),
                             start: taskClock(23, 0), end: taskClock(1, 30))
        for row in [start, end] {
            #expect(throws: MCPFailure.invalidInput) {
                try store.addFromMCP([row], now: now, calendar: taskLondon)
            }
        }
    }
}
