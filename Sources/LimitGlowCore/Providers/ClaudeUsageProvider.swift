import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct ClaudeUsageProvider: UsageProvider {
    public let id: ProviderID = .claude

    private let httpClient: any HTTPClient
    private let cache: SnapshotCache
    private let currentDate: @Sendable () -> Date
    private let authorization: @Sendable () async throws -> String

    public init(
        httpClient: any HTTPClient,
        cache: SnapshotCache,
        currentDate: @escaping @Sendable () -> Date,
        authorization: @escaping @Sendable () async throws -> String
    ) {
        self.httpClient = httpClient
        self.cache = cache
        self.currentDate = currentDate
        self.authorization = authorization
    }

    public func fetchUsage() async throws -> UsageSnapshot {
        let fetchedAt = currentDate()
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        request.httpMethod = "GET"
        do {
            request.setValue(try await authorization(), forHTTPHeaderField: "Authorization")
        } catch {
            return try await staleSnapshot(at: fetchedAt, otherwise: .transport)
        }

        let response: HTTPResponse
        do {
            response = try await httpClient.send(request)
        } catch {
            return try await staleSnapshot(at: fetchedAt, otherwise: .transport)
        }

        switch response.statusCode {
        case 200:
            do {
                let snapshot = try ClaudeStatuslineParser.parse(response.data, fetchedAt: fetchedAt)
                await cache.storeLastGood(snapshot)
                return snapshot
            } catch {
                return UsageSnapshot(provider: id, windows: [], fetchedAt: fetchedAt, status: .error("malformed response"))
            }
        case 401, 403:
            return UsageSnapshot(provider: id, windows: [], fetchedAt: fetchedAt, status: .unavailable)
        case 429:
            return try await staleSnapshot(at: fetchedAt, otherwise: .rateLimited)
        default:
            return try await staleSnapshot(at: fetchedAt, otherwise: .transport)
        }
    }

    private func staleSnapshot(at date: Date, otherwise error: ProviderFetchError) async throws -> UsageSnapshot {
        guard let cached = await cache.snapshot(at: date), cached.provider == id else {
            throw error
        }
        return UsageSnapshot(provider: id, windows: cached.windows, fetchedAt: cached.fetchedAt, status: .stale)
    }
}
