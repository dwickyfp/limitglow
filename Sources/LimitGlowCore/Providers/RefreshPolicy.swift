import Foundation

public struct RefreshPolicy: Sendable {
    public let pollingInterval: TimeInterval
    public let staleThreshold: TimeInterval
    public let baseRetryDelay: TimeInterval
    public let maxRetryDelay: TimeInterval
    public let jitterRange: ClosedRange<Double>

    public init(
        pollingInterval: TimeInterval,
        staleThreshold: TimeInterval,
        baseRetryDelay: TimeInterval,
        maxRetryDelay: TimeInterval,
        jitterRange: ClosedRange<Double>
    ) {
        self.pollingInterval = Self.nonnegativeFinite(pollingInterval)
        self.staleThreshold = Self.nonnegativeFinite(staleThreshold)
        self.baseRetryDelay = Self.nonnegativeFinite(baseRetryDelay)
        self.maxRetryDelay = Self.nonnegativeFinite(maxRetryDelay)
        self.jitterRange = Self.nonnegativeFinite(jitterRange)
    }

    public func retryDelay(attempt: Int, jitter: Double) -> TimeInterval {
        let boundedAttempt = max(attempt, 0)
        let boundedJitter = jitter.isFinite ? min(max(jitter, 0), 1) : 0
        let multiplier = jitterRange.lowerBound + boundedJitter * (jitterRange.upperBound - jitterRange.lowerBound)
        guard baseRetryDelay > 0, multiplier > 0, maxRetryDelay > 0 else {
            return 0
        }
        let exponentialDelay = baseRetryDelay * pow(2, Double(boundedAttempt))
        return min(exponentialDelay * multiplier, maxRetryDelay)
    }

    private static func nonnegativeFinite(_ value: Double) -> Double {
        value.isFinite ? max(value, 0) : 0
    }

    private static func nonnegativeFinite(_ range: ClosedRange<Double>) -> ClosedRange<Double> {
        guard range.lowerBound.isFinite, range.upperBound.isFinite else {
            return 0...0
        }
        return max(range.lowerBound, 0) ... max(range.upperBound, 0)
    }
}
