import Foundation

public enum ActivityState: String, Sendable, Codable, CaseIterable {
    case idle
    case receiving
    case thinking
    case toolRunning = "tool_running"
    case responding
    case completed
    case waitingApproval = "waiting_approval"
    case rateLimited = "rate_limited"
    case offline
    case error
    case cancelled
}

public enum PrivacyMode: String, Sendable, Codable, CaseIterable {
    case minimal
    case standard
    case contextual
    case full
}

public struct ActivityEvent: Sendable, Equatable {
    public let version: Int
    public let source: String
    public let sessionID: String
    public let state: ActivityState
    public let model: String?
    public let tool: String?
    public let taskSummary: String?
    public let detail: [String: String]
    public let startedAt: Date

    public init(
        version: Int,
        source: String,
        sessionID: String,
        state: ActivityState,
        model: String?,
        tool: String?,
        taskSummary: String?,
        detail: [String: String],
        startedAt: Date
    ) {
        self.version = version
        self.source = source
        self.sessionID = sessionID
        self.state = state
        self.model = model
        self.tool = tool
        self.taskSummary = taskSummary
        self.detail = detail
        self.startedAt = startedAt
    }
}
