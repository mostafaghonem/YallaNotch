import Foundation
import Testing
@testable import NotchCore

struct TrayPromiseBatchTests {
    private func item(_ name: String) -> TrayItem {
        TrayItem(
            id: UUID(), bookmark: Data(), name: name, path: "/x/\(name)",
            addedAt: Date(timeIntervalSince1970: 0), isOwnedCopy: true)
    }

    private func batch(_ fileCounts: Int...) -> TrayPromiseBatch {
        var batch = TrayPromiseBatch()
        fileCounts.forEach { batch.expect(fileCount: $0) }
        return batch
    }

    @Test func finishesOnceWithEverythingThatArrived() {
        let (a, b, c) = (item("a"), item("b"), item("c"))
        var drop = batch(2, 1)
        #expect(drop.receive(a) == .waiting)
        #expect(drop.receive(b) == .waiting)
        #expect(drop.receive(c) == .finished(items: [a, b, c], failed: false))
    }

    @Test func saysThatSomeFailed() {
        let a = item("a")
        var drop = batch(1, 1)
        #expect(drop.receive(nil) == .waiting)
        #expect(drop.receive(a) == .finished(items: [a], failed: true))
    }

    @Test func allCanFail() {
        var drop = batch(1, 1)
        #expect(drop.receive(nil) == .waiting)
        #expect(drop.receive(nil) == .finished(items: [], failed: true))
    }

    @Test func aPromiseThatNamesNothingCountsAsOne() {
        let a = item("a")
        var drop = batch(0)
        #expect(drop.receive(a) == .finished(items: [a], failed: false))
        #expect(drop.receive(item("b")) == .extra)
    }
}
