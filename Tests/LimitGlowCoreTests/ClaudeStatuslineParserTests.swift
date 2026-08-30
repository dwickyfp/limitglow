import Foundation
import Testing
@testable import LimitGlowCore

struct ClaudeStatuslineParserTests {
    @Test func parsesFullPayload() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appending(path: "Fixtures/claude-statusline.json")
        let data = try Data(contentsOf: fixtureURL)
        let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)

        let snapshot = try ClaudeStatuslineParser.parse(data, fetchedAt: fetchedAt)

        #expect(snapshot.provider == .claude)
        #expect(snapshot.status == .live)
        #expect(snapshot.fetchedAt == fetchedAt)
        #expect(snapshot.windows == [
            WindowUsage(kind: .session, usedPercent: 42.5, resetsAt: Date(timeIntervalSince1970: 1_743_872_400)),
            WindowUsage(kind: .weekly, usedPercent: 28.3, resetsAt: Date(timeIntervalSince1970: 1_744_300_800))
        ])
    }

    @Test func acceptsMissingResetTimestamp() throws {
        let data = Data(#"{"rate_limits":{"five_hour":{"used_percentage":12},"seven_day":{"used_percentage":34,"resets_at":1744300800}}}"#.utf8)

        let snapshot = try ClaudeStatuslineParser.parse(data, fetchedAt: .distantPast)

        #expect(snapshot.windows[0].resetsAt == nil)
        #expect(snapshot.windows[1].resetsAt == Date(timeIntervalSince1970: 1_744_300_800))
    }

    @Test func acceptsOneWindow() throws {
        let data = Data(#"{"rate_limits":{"seven_day":{"used_percentage":21}}}"#.utf8)

        let snapshot = try ClaudeStatuslineParser.parse(data, fetchedAt: .distantPast)

        #expect(snapshot.windows == [WindowUsage(kind: .weekly, usedPercent: 21, resetsAt: nil)])
    }

    @Test func rejectsMalformedJSONWithTypedError() {
        let secret = "token-private-value"
        let data = Data("{\"authorization\":\"\(secret)\"".utf8)

        #expect(throws: ClaudeStatuslineParseError.malformedPayload) {
            try ClaudeStatuslineParser.parse(data, fetchedAt: .distantPast)
        }
        #expect(String(describing: ClaudeStatuslineParseError.malformedPayload).contains(secret) == false)
    }

    @Test func clampsOutOfRangePercentages() throws {
        let data = Data(#"{"rate_limits":{"five_hour":{"used_percentage":-2},"seven_day":{"used_percentage":104}}}"#.utf8)

        let snapshot = try ClaudeStatuslineParser.parse(data, fetchedAt: .distantPast)

        #expect(snapshot.windows.map(\.usedPercent) == [0, 100])
    }

    @Test func rejectsNonFinitePercentageAsMalformed() {
        let data = Data(#"{"rate_limits":{"five_hour":{"used_percentage":NaN}}}"#.utf8)

        #expect(throws: ClaudeStatuslineParseError.malformedPayload) {
            try ClaudeStatuslineParser.parse(data, fetchedAt: .distantPast)
        }
    }
}
