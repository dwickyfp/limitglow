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

    @Test("Retry delay stays finite for extreme exponential growth")
    func retryDelayExtremeAttempt() {
        let policy = RefreshPolicy(
            pollingInterval: 60,
            staleThreshold: 180,
            baseRetryDelay: 2,
            maxRetryDelay: 30,
            jitterRange: 1...1
        )

        let delay = policy.retryDelay(attempt: .max, jitter: 0)
        #expect(delay == 30)
        #expect(delay.isFinite)
    }

    @Test("Zero base delay remains zero after exponential overflow")
    func zeroBaseRetryDelay() {
        let policy = RefreshPolicy(
            pollingInterval: 60,
            staleThreshold: 180,
            baseRetryDelay: 0,
            maxRetryDelay: 30,
            jitterRange: 1...1
        )

        #expect(policy.retryDelay(attempt: .max, jitter: 0) == 0)
    }

    @Test("Zero jitter multiplier remains zero after exponential overflow")
    func zeroJitterMultiplier() {
        let policy = RefreshPolicy(
            pollingInterval: 60,
            staleThreshold: 180,
            baseRetryDelay: 2,
            maxRetryDelay: 30,
            jitterRange: 0...0
        )

        #expect(policy.retryDelay(attempt: .max, jitter: 0) == 0)
    }

    @Test("Retry delay equals the cap at its exact boundary")
    func retryDelayExactCapBoundary() {
        let policy = RefreshPolicy(
            pollingInterval: 60,
            staleThreshold: 180,
            baseRetryDelay: 2,
            maxRetryDelay: 16,
            jitterRange: 1...1
        )

        #expect(policy.retryDelay(attempt: 3, jitter: 0) == 16)
    }

    @Test("Configuration normalizes negative and non-finite values")
    func invalidConfiguration() {
        let policy = RefreshPolicy(
            pollingInterval: -.infinity,
            staleThreshold: -1,
            baseRetryDelay: .nan,
            maxRetryDelay: .infinity,
            jitterRange: -1 ... .infinity
        )

        #expect(policy.pollingInterval == 0)
        #expect(policy.staleThreshold == 0)
        #expect(policy.baseRetryDelay == 0)
        #expect(policy.maxRetryDelay == 0)
        #expect(policy.jitterRange == 0...0)
        #expect(policy.retryDelay(attempt: .max, jitter: 1) == 0)
    }
}
