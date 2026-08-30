import Foundation
import Testing
@testable import LimitGlowCore

struct CodexUsageParserTests {
    @Test func parsesFullPayloadAndIgnoresUnknownFields() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appending(path: "Fixtures/codex-usage.json")
        let data = try Data(contentsOf: fixtureURL)
        let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)

        let snapshot = try CodexUsageParser.parse(data, fetchedAt: fetchedAt)

        #expect(snapshot.provider == .codex)
        #expect(snapshot.status == .live)
        #expect(snapshot.fetchedAt == fetchedAt)
        #expect(snapshot.windows == [
            WindowUsage(kind: .session, usedPercent: 42.5, resetsAt: Date(timeIntervalSince1970: 1_743_872_400)),
            WindowUsage(kind: .weekly, usedPercent: 28.3, resetsAt: Date(timeIntervalSince1970: 1_744_300_800))
        ])
    }

    @Test func acceptsMissingResetAndOneWindow() throws {
        let data = Data(#"{"secondary_window":{"used_percent":21},"credit_balance":{"amount":50}}"#.utf8)

        let snapshot = try CodexUsageParser.parse(data, fetchedAt: .distantPast)

        #expect(snapshot.windows == [WindowUsage(kind: .weekly, usedPercent: 21, resetsAt: nil)])
    }

    @Test(arguments: ["{}", #"{"credit_balance":{"amount":50}}"#])
    func rejectsPayloadsWithoutRecognizedWindows(_ json: String) {
        #expect(throws: CodexUsageParseError.malformedPayload) {
            try CodexUsageParser.parse(Data(json.utf8), fetchedAt: .distantPast)
        }
    }

    @Test func rejectsMalformedJSONWithPayloadFreeTypedError() {
        let secret = "token-private-value"
        let data = Data("{\"authorization\":\"\(secret)\"".utf8)
        let error: any Error

        do {
            _ = try CodexUsageParser.parse(data, fetchedAt: .distantPast)
            Issue.record("Expected malformed payload error")
            return
        } catch let thrownError {
            error = thrownError
        }

        #expect(error as? CodexUsageParseError == .malformedPayload)
        #expect(String(describing: error).contains(secret) == false)
    }

    @Test func clampsOutOfRangePercentages() throws {
        let data = Data(#"{"primary_window":{"used_percent":-2},"secondary_window":{"used_percent":104}}"#.utf8)

        let snapshot = try CodexUsageParser.parse(data, fetchedAt: .distantPast)

        #expect(snapshot.windows.map(\.usedPercent) == [0, 100])
    }
}
