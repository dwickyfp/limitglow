import Foundation

public enum ClaudeStatuslineParseError: Error, Sendable, Equatable {
    case malformedPayload
}

public enum ClaudeStatuslineParser {
    public static func parse(_ data: Data, fetchedAt: Date) throws -> UsageSnapshot {
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: data)
        } catch {
            throw ClaudeStatuslineParseError.malformedPayload
        }

        let windows = [
            payload.rateLimits.fiveHour.map {
                WindowUsage(
                    kind: .session,
                    usedPercent: $0.usedPercentage,
                    resetsAt: $0.resetsAt.map(Date.init(timeIntervalSince1970:))
                )
            },
            payload.rateLimits.sevenDay.map {
                WindowUsage(
                    kind: .weekly,
                    usedPercent: $0.usedPercentage,
                    resetsAt: $0.resetsAt.map(Date.init(timeIntervalSince1970:))
                )
            }
        ].compactMap { $0 }

        return UsageSnapshot(
            provider: .claude,
            windows: windows,
            fetchedAt: fetchedAt,
            status: .live
        )
    }
}

private struct Payload: Decodable {
    let rateLimits: RateLimits

    enum CodingKeys: String, CodingKey {
        case rateLimits = "rate_limits"
    }
}

private struct RateLimits: Decodable {
    let fiveHour: RateLimitWindow?
    let sevenDay: RateLimitWindow?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
    }
}

private struct RateLimitWindow: Decodable {
    let usedPercentage: Double
    let resetsAt: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
    }
}
