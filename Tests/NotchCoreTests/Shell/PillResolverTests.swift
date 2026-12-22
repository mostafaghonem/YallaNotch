import Foundation
import Testing
@testable import NotchCore

struct PillResolverTests {
    let timer = PillCandidate(kind: .timer, activatedAt: Date(timeIntervalSinceReferenceDate: 1))
    let music = PillCandidate(kind: .music, activatedAt: Date(timeIntervalSinceReferenceDate: 2))

    let prayer = PillCandidate(kind: .prayer, activatedAt: Date(timeIntervalSinceReferenceDate: 3))

    @Test func caseOrderIsPriority() {
        #expect(PillKind.allCases == [.timer, .prayer, .music])
        #expect(PillResolver.resolve([music, prayer, timer], disabled: []) == .timer)
        #expect(PillResolver.resolve([music, prayer], disabled: []) == .prayer)
    }

    @Test func disabledKindsAreSkipped() {
        #expect(PillResolver.resolve([timer, music], disabled: [.timer]) == .music)
        #expect(PillResolver.resolve([timer, music], disabled: [.timer, .music]) == nil)
    }

    @Test func noCandidatesGiveNoPill() {
        #expect(PillResolver.resolve([], disabled: []) == nil)
    }
}
