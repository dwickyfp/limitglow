import Foundation
import Testing
@testable import LimitGlowCore

@Suite("RefreshPolicyTests")
struct RefreshPolicyTests {
    @Test("Retry delay grows exponentially from a zero-based attempt")
    func retryDelayProgression() {
        let policy = RefreshPolicy(
            pollingInterval: 60,
            staleThreshold: 180,
            baseRetryDelay: 2,
            maxRetryDelay: 30,
            jitterRange: 0.5...1.5
        )

        #expect(policy.retryDelay(attempt: 0, jitter: 0.5) == 2)
        #expect(policy.retryDelay(attempt: 1, jitter: 0.5) == 4)
        #expect(policy.retryDelay(attempt: 2, jitter: 0.5) == 8)
    }

    @Test("Retry delay is capped after exponential growth")
    func retryDelayCap() {
        let policy = RefreshPolicy(
            pollingInterval: 60,
            staleThreshold: 180,
            baseRetryDelay: 2,
            maxRetryDelay: 10,
            jitterRange: 1...1
        )

        #expect(policy.retryDelay(attempt: 4, jitter: 0) == 10)
    }

    @Test("Retry inputs clamp to supported boundaries")
    func retryInputBoundaries() {
        let policy = RefreshPolicy(
            pollingInterval: 60,
            staleThreshold: 180,
            baseRetryDelay: 4,
            maxRetryDelay: 100,
            jitterRange: 0.5...1.5
        )

        #expect(policy.retryDelay(attempt: -1, jitter: -1) == 2)
        #expect(policy.retryDelay(attempt: 0, jitter: 2) == 6)
        #expect(policy.retryDelay(attempt: 0, jitter: .nan) == 2)
    }
}
