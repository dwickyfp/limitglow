import Foundation
import Testing
@testable import LimitGlowCore

@Suite("UsageProviderTests")
struct UsageProviderTests {
    private let now = Date(timeIntervalSince1970: 10_000)

    @Test("Claude valid response uses ephemeral authorization and stores live snapshot")
    func claudeValidResponse() async throws {
        let data = Data(#"{"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":11000}}}"#.utf8)
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 200, data: data))
        let cache = SnapshotCache(staleThreshold: 60)
        let provider = claude(client: client, cache: cache)

        let snapshot = try await provider.fetchUsage()

        #expect(snapshot == UsageSnapshot(provider: .claude, windows: [
            WindowUsage(kind: .session, usedPercent: 42, resetsAt: Date(timeIntervalSince1970: 11_000))
        ], fetchedAt: now, status: .live))
        #expect(await cache.snapshot(at: now) == snapshot)
        #expect(await client.capturedRequests() == [
            .init(url: URL(string: "https://api.anthropic.com/api/oauth/usage"), method: "GET", hasAuthorization: true)
        ])
    }

    @Test("Codex valid response uses its endpoint and stores live snapshot")
    func codexValidResponse() async throws {
        let data = Data(#"{"primary_window":{"used_percent":27,"reset_at":12000}}"#.utf8)
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 200, data: data))
        let cache = SnapshotCache(staleThreshold: 60)
        let provider = codex(client: client, cache: cache)

        let snapshot = try await provider.fetchUsage()

        #expect(snapshot.provider == .codex)
        #expect(snapshot.status == .live)
        #expect(await cache.snapshot(at: now) == snapshot)
        #expect(await client.capturedRequests() == [
            .init(url: URL(string: "https://chatgpt.com/backend-api/wham/usage"), method: "GET", hasAuthorization: true)
        ])
    }

    @Test("Authentication responses are unavailable and preserve last-good", arguments: ProviderID.allCases, [401, 403])
    func authenticationFailure(providerID: ProviderID, statusCode: Int) async throws {
        let cache = SnapshotCache(staleThreshold: 60)
        let live = cachedSnapshot(provider: providerID)
        await cache.storeLastGood(live)
        let client = MockHTTPClient(response: HTTPResponse(statusCode: statusCode, data: Data("secret-body".utf8)))

        let result = try await provider(id: providerID, client: client, cache: cache).fetchUsage()

        #expect(result == UsageSnapshot(provider: providerID, windows: [], fetchedAt: now, status: .unavailable))
        #expect(await cache.snapshot(at: now) == live)
    }

    @Test("Rate limiting returns stale last-good", arguments: ProviderID.allCases)
    func rateLimitedWithCache(providerID: ProviderID) async throws {
        let cache = SnapshotCache(staleThreshold: 600)
        let live = cachedSnapshot(provider: providerID)
        await cache.storeLastGood(live)
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 429, data: Data("unknown-token".utf8)))

        let result = try await provider(id: providerID, client: client, cache: cache).fetchUsage()

        #expect(result == UsageSnapshot(provider: providerID, windows: live.windows, fetchedAt: live.fetchedAt, status: .stale))
    }

    @Test("Rate limiting without cache throws rate-limited", arguments: ProviderID.allCases)
    func rateLimitedWithoutCache(providerID: ProviderID) async {
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 429, data: Data("unknown-token".utf8)))

        await #expect(throws: ProviderFetchError.rateLimited) {
            try await provider(id: providerID, client: client, cache: SnapshotCache(staleThreshold: 60)).fetchUsage()
        }
    }

    @Test("HTTP transport failure returns stale last-good", arguments: ProviderID.allCases)
    func transportWithCache(providerID: ProviderID) async throws {
        let cache = SnapshotCache(staleThreshold: 600)
        let live = cachedSnapshot(provider: providerID)
        await cache.storeLastGood(live)
        let client = MockHTTPClient(error: MockHTTPClient.StubError.transport)

        let result = try await provider(id: providerID, client: client, cache: cache).fetchUsage()

        #expect(result == UsageSnapshot(provider: providerID, windows: live.windows, fetchedAt: live.fetchedAt, status: .stale))
    }

    @Test("HTTP transport failure without cache throws transport", arguments: ProviderID.allCases)
    func transportWithoutCache(providerID: ProviderID) async {
        let client = MockHTTPClient(error: SecretTransportError())

        await #expect(throws: ProviderFetchError.transport) {
            try await provider(id: providerID, client: client, cache: SnapshotCache(staleThreshold: 60)).fetchUsage()
        }
    }

    @Test("Server errors return stale last-good", arguments: ProviderID.allCases, [500, 503])
    func serverErrorWithCache(providerID: ProviderID, statusCode: Int) async throws {
        let cache = SnapshotCache(staleThreshold: 600)
        let live = cachedSnapshot(provider: providerID)
        await cache.storeLastGood(live)
        let client = MockHTTPClient(response: HTTPResponse(statusCode: statusCode, data: Data("secret-body".utf8)))

        let result = try await provider(id: providerID, client: client, cache: cache).fetchUsage()

        #expect(result == UsageSnapshot(provider: providerID, windows: live.windows, fetchedAt: live.fetchedAt, status: .stale))
    }

    @Test("Server errors without cache throw transport", arguments: ProviderID.allCases, [500, 503])
    func serverErrorWithoutCache(providerID: ProviderID, statusCode: Int) async {
        let client = MockHTTPClient(response: HTTPResponse(statusCode: statusCode, data: Data("secret-body".utf8)))

        await #expect(throws: ProviderFetchError.transport) {
            try await provider(id: providerID, client: client, cache: SnapshotCache(staleThreshold: 60)).fetchUsage()
        }
    }

    @Test("Malformed Claude response is an error and does not populate cache")
    func malformedClaudeWithoutCache() async throws {
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 200, data: Data("raw-secret".utf8)))
        let cache = SnapshotCache(staleThreshold: 60)

        let result = try await claude(client: client, cache: cache).fetchUsage()

        #expect(result == UsageSnapshot(provider: .claude, windows: [], fetchedAt: now, status: .error("malformed response")))
        #expect(await cache.snapshot(at: now) == nil)
    }

    @Test("Malformed Codex response preserves last-good without reporting it live")
    func malformedCodexWithCache() async throws {
        let cache = SnapshotCache(staleThreshold: 60)
        let live = cachedSnapshot(provider: .codex)
        await cache.storeLastGood(live)
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 200, data: Data(#"{"plan_type":"unknown-token"}"#.utf8)))

        let result = try await codex(client: client, cache: cache).fetchUsage()

        #expect(result == UsageSnapshot(provider: .codex, windows: [], fetchedAt: now, status: .error("malformed response")))
        #expect(await cache.snapshot(at: now) == live)
    }

    @Test("Authorization failure returns stale last-good without leaking credentials", arguments: ProviderID.allCases)
    func authorizationFailureWithCache(providerID: ProviderID) async throws {
        let cache = SnapshotCache(staleThreshold: 60)
        let live = cachedSnapshot(provider: providerID)
        await cache.storeLastGood(live)
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 200, data: Data()))
        let provider = provider(id: providerID, client: client, cache: cache) {
            throw SecretTransportError()
        }

        let result = try await provider.fetchUsage()

        #expect(result == UsageSnapshot(provider: providerID, windows: live.windows, fetchedAt: live.fetchedAt, status: .stale))
        #expect(!String(describing: result).contains("Bearer private-token"))
        #expect(await client.capturedRequests().isEmpty)
    }

    @Test("Authorization failure without cache throws sanitized transport", arguments: ProviderID.allCases)
    func authorizationFailureWithoutCache(providerID: ProviderID) async {
        let client = MockHTTPClient(response: HTTPResponse(statusCode: 200, data: Data()))
        let provider = provider(
            id: providerID,
            client: client,
            cache: SnapshotCache(staleThreshold: 60)
        ) {
            throw SecretTransportError()
        }

        do {
            _ = try await provider.fetchUsage()
            Issue.record("Expected transport failure")
        } catch {
            #expect(error as? ProviderFetchError == .transport)
            #expect(!String(describing: error).contains("Bearer private-token"))
        }
        #expect(await client.capturedRequests().isEmpty)
    }

    @Test("Provider errors never describe response bodies, tokens, or transport details")
    func errorsAreSanitized() async {
        let values = [
            String(describing: ProviderFetchError.rateLimited),
            String(describing: ProviderFetchError.transport)
        ]
        #expect(values.allSatisfy { !$0.contains("unknown-token") && !$0.contains("raw-secret") })

        let client = MockHTTPClient(error: SecretTransportError())
        do {
            _ = try await claude(client: client, cache: SnapshotCache(staleThreshold: 60)).fetchUsage()
            Issue.record("Expected transport failure")
        } catch {
            #expect(!String(describing: error).contains("Bearer private-token"))
        }
    }

    private func claude(client: MockHTTPClient, cache: SnapshotCache) -> ClaudeUsageProvider {
        ClaudeUsageProvider(httpClient: client, cache: cache, currentDate: { now }, authorization: { "Bearer claude-secret" })
    }

    private func codex(client: MockHTTPClient, cache: SnapshotCache) -> CodexUsageProvider {
        CodexUsageProvider(httpClient: client, cache: cache, currentDate: { now }, authorization: { "Bearer codex-secret" })
    }

    private func provider(
        id: ProviderID,
        client: MockHTTPClient,
        cache: SnapshotCache,
        authorization: @escaping @Sendable () async throws -> String = { "Bearer test-secret" }
    ) -> any UsageProvider {
        switch id {
        case .claude:
            ClaudeUsageProvider(httpClient: client, cache: cache, currentDate: { now }, authorization: authorization)
        case .codex:
            CodexUsageProvider(httpClient: client, cache: cache, currentDate: { now }, authorization: authorization)
        }
    }

    private func cachedSnapshot(provider: ProviderID) -> UsageSnapshot {
        UsageSnapshot(provider: provider, windows: [WindowUsage(kind: .weekly, usedPercent: 81, resetsAt: nil)], fetchedAt: now.addingTimeInterval(-10), status: .live)
    }
}

private struct SecretTransportError: Error, CustomStringConvertible {
    let description = "Bearer private-token"
}
