import NotchCore
import Testing

struct RestartPolicyTests {
    @Test func waitsLongerEachTimeAndThenGivesUp() {
        var policy = RestartPolicy()
        var delays: [Double?] = []
        for _ in 0..<6 { delays.append(policy.delayAfterFailure(ranFor: 0.1)) }
        #expect(delays == [1, 2, 4, 8, 16, nil])
        let after = policy.delayAfterFailure(ranFor: 0.1)
        #expect(after == nil)
    }

    @Test func aLongRunForgivesEarlierFailures() {
        var policy = RestartPolicy()
        _ = policy.delayAfterFailure(ranFor: 0)
        _ = policy.delayAfterFailure(ranFor: 0)
        let afterHealthy = policy.delayAfterFailure(ranFor: 30)
        let next = policy.delayAfterFailure(ranFor: 29)
        #expect(afterHealthy == 1)
        #expect(next == 2)
    }

    @Test func resetStartsAgain() {
        var policy = RestartPolicy()
        for _ in 0..<6 { _ = policy.delayAfterFailure(ranFor: 0) }
        policy.reset()
        let first = policy.delayAfterFailure(ranFor: 0)
        #expect(first == 1)
    }
}
