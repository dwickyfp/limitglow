import Foundation

public enum CodexUsageParseError: Error, Sendable, Equatable {
    case malformedPayload
}

public enum CodexUsageParser {
    public static func parse(_ data: Data, fetchedAt: Date) throws -> UsageSnapshot {
        let payload: CodexUsagePayload
        do {
            payload = try JSONDecoder().decode(CodexUsagePayload.self, from: data)
        } catch {
            throw CodexUsageParseError.malformedPayload
        }

        guard payload.primaryWindow != nil || payload.secondaryWindow != nil else {
            throw CodexUsageParseError.malformedPayload
        }

        let windows = [
            payload.primaryWindow.map {
                WindowUsage(
                    kind: .session,
                    usedPercent: $0.usedPercent,
                    resetsAt: $0.resetAt.map(Date.init(timeIntervalSince1970:))
                )
            },
            payload.secondaryWindow.map {
                WindowUsage(
                    kind: .weekly,
                    usedPercent: $0.usedPercent,
                    resetsAt: $0.resetAt.map(Date.init(timeIntervalSince1970:))
                )
            }
        ].compactMap { $0 }

        return UsageSnapshot(
            provider: .codex,
            windows: windows,
            fetchedAt: fetchedAt,
            status: .live
        )
    }
}

private struct CodexUsagePayload: Decodable {
    let primaryWindow: CodexUsageWindow?
    let secondaryWindow: CodexUsageWindow?

    enum CodingKeys: String, CodingKey {
        case primaryWindow = "primary_window"
        case secondaryWindow = "secondary_window"
    }
}

private struct CodexUsageWindow: Decodable {
    let usedPercent: Double
    let resetAt: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case usedPercent = "used_percent"
        case resetAt = "reset_at"
    }
}
