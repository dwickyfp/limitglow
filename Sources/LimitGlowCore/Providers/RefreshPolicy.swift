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
        self.pollingInterval = pollingInterval
        self.staleThreshold = staleThreshold
        self.baseRetryDelay = baseRetryDelay
        self.maxRetryDelay = maxRetryDelay
        self.jitterRange = jitterRange
    }

    public func retryDelay(attempt: Int, jitter: Double) -> TimeInterval {
        let boundedAttempt = max(attempt, 0)
        let boundedJitter = jitter.isFinite ? min(max(jitter, 0), 1) : 0
        let exponentialDelay = baseRetryDelay * pow(2, Double(boundedAttempt))
        let multiplier = jitterRange.lowerBound + boundedJitter * (jitterRange.upperBound - jitterRange.lowerBound)
        return min(exponentialDelay * multiplier, maxRetryDelay)
    }
}
