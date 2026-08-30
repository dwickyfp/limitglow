import Foundation

public enum ProviderID: String, Sendable, Codable, CaseIterable {
    case claude
    case codex
}

public enum ProviderStatus: Sendable, Equatable {
    case live
    case stale
    case unavailable
    case error(String)
}

public enum WindowKind: String, Sendable, Codable, CaseIterable {
    case session
    case weekly
}

public struct WindowUsage: Sendable, Equatable {
    public let kind: WindowKind
    public let usedPercent: Double
    public let resetsAt: Date?

    public init(kind: WindowKind, usedPercent: Double, resetsAt: Date?) {
        self.kind = kind
        if usedPercent.isNaN {
            self.usedPercent = 0
        } else {
            self.usedPercent = min(max(usedPercent, 0), 100)
        }
        self.resetsAt = resetsAt
    }
}

public struct UsageSnapshot: Sendable, Equatable {
    public let provider: ProviderID
    public let windows: [WindowUsage]
    public let fetchedAt: Date
    public let status: ProviderStatus

    public init(provider: ProviderID, windows: [WindowUsage], fetchedAt: Date, status: ProviderStatus) {
        self.provider = provider
        self.windows = windows
        self.fetchedAt = fetchedAt
        self.status = status
    }
}
