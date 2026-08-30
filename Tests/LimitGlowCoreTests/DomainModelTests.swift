import Foundation
import Testing
@testable import LimitGlowCore

@Suite("DomainModelTests")
struct DomainModelTests {
    @Test("WindowUsage clamps finite percentages")
    func windowUsageClampsFinitePercentages() {
        let below = WindowUsage(kind: .session, usedPercent: -12, resetsAt: nil)
        let within = WindowUsage(kind: .weekly, usedPercent: 42.5, resetsAt: nil)
        let above = WindowUsage(kind: .session, usedPercent: 120, resetsAt: nil)

        #expect(below.usedPercent == 0)
        #expect(within.usedPercent == 42.5)
        #expect(above.usedPercent == 100)
    }

    @Test("WindowUsage maps non-finite percentages")
    func windowUsageMapsNonFinitePercentages() {
        #expect(WindowUsage(kind: .session, usedPercent: .nan, resetsAt: nil).usedPercent == 0)
        #expect(WindowUsage(kind: .session, usedPercent: .infinity, resetsAt: nil).usedPercent == 100)
        #expect(WindowUsage(kind: .session, usedPercent: -.infinity, resetsAt: nil).usedPercent == 0)
    }

    @Test("UsageSnapshot represents provider status and optional reset")
    func usageSnapshotContracts() {
        let fetchedAt = Date(timeIntervalSince1970: 1_000)
        let reset = Date(timeIntervalSince1970: 2_000)
        let windows = [WindowUsage(kind: .session, usedPercent: 25, resetsAt: reset), WindowUsage(kind: .weekly, usedPercent: 50, resetsAt: nil)]
        let snapshot = UsageSnapshot(provider: .claude, windows: windows, fetchedAt: fetchedAt, status: .error("auth"))
        #expect(ProviderID.allCases == [.claude, .codex])
        #expect(snapshot == UsageSnapshot(provider: .claude, windows: windows, fetchedAt: fetchedAt, status: .error("auth")))
        #expect(snapshot.windows[0].resetsAt == reset)
        #expect(snapshot.windows[1].resetsAt == nil)
    }

    @Test("ActivityState and PrivacyMode preserve Codable raw values")
    func activityAndPrivacyCodableRoundTrips() throws {
        let states: [(ActivityState, String)] = [
            (.idle, "idle"), (.receiving, "receiving"), (.thinking, "thinking"),
            (.toolRunning, "tool_running"), (.responding, "responding"), (.completed, "completed"),
            (.waitingApproval, "waiting_approval"), (.rateLimited, "rate_limited"),
            (.offline, "offline"), (.error, "error"), (.cancelled, "cancelled")
        ]
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for (state, rawValue) in states {
            #expect(state.rawValue == rawValue)
            #expect(try decoder.decode(ActivityState.self, from: encoder.encode(state)) == state)
        }
        for mode in PrivacyMode.allCases {
            #expect(try decoder.decode(PrivacyMode.self, from: encoder.encode(mode)) == mode)
        }
        #expect(PrivacyMode.allCases == [.minimal, .standard, .contextual, .full])
    }

    @Test("ActivityEvent constructs and compares by value")
    func activityEventValueSemantics() {
        let startedAt = Date(timeIntervalSince1970: 3_000)
        let event = ActivityEvent(
            version: 1, source: "claude", sessionID: "session-1", state: .toolRunning,
            model: "opus", tool: "terminal", taskSummary: "Build models",
            detail: ["command": "swift test"], startedAt: startedAt
        )
        let copy = ActivityEvent(
            version: 1, source: "claude", sessionID: "session-1", state: .toolRunning,
            model: "opus", tool: "terminal", taskSummary: "Build models",
            detail: ["command": "swift test"], startedAt: startedAt
        )
        #expect(event == copy)
        #expect(event.version == 1)
        #expect(event.detail == ["command": "swift test"])
    }
}
