import Foundation
import Testing
@testable import NotchCore

struct PillResolverTests {
    let timer = PillCandidate(kind: .timer, activatedAt: Date(timeIntervalSinceReferenceDate: 1))
    let music = PillCandidate(kind: .music, activatedAt: Date(timeIntervalSinceReferenceDate: 2))

    @Test func caseOrderIsPriority() {
        #expect(PillKind.allCases == [.timer, .music])
        #expect(PillResolver.resolve([music, timer], disabled: []) == .timer)
    }

    @Test func disabledKindsAreSkipped() {
        #expect(PillResolver.resolve([timer, music], disabled: [.timer]) == .music)
        #expect(PillResolver.resolve([timer, music], disabled: [.timer, .music]) == nil)
    }

    @Test func noCandidatesGiveNoPill() {
        #expect(PillResolver.resolve([], disabled: []) == nil)
    }
}
