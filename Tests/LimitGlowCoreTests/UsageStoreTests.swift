import Foundation
import Testing
@testable import LimitGlowCore

@Suite("UsageStoreTests")
@MainActor
struct UsageStoreTests {
    @Test("Successful refresh stores the provider snapshot verbatim")
    func successfulRefresh() async {
        let expected = snapshot(provider: .claude, percent: 42, time: 1_000, status: .live)
        let store = UsageStore(providers: [StubUsageProvider(id: .claude, results: [.success(expected)])])

        await store.refresh(.claude)

        #expect(store.snapshot(for: .claude) == expected)
        #expect(store.lastError(for: .claude) == nil)
    }

    @Test("One provider completing does not wait for or mutate the other")
    func independentRefresh() async {
        let claude = snapshot(provider: .claude, percent: 20, time: 2_000, status: .live)
        let claudeProvider = GatedUsageProvider(id: .claude)
        let codexProvider = GatedUsageProvider(id: .codex)
        let store = UsageStore(providers: [claudeProvider, codexProvider])
        let claudeRefresh = Task { await store.refresh(.claude) }
        let codexRefresh = Task { await store.refresh(.codex) }
        await claudeProvider.waitUntilFetchStarted(0)
        await codexProvider.waitUntilFetchStarted(0)

        await claudeProvider.complete(0, with: .success(claude))
        await claudeRefresh.value

        #expect(store.snapshot(for: .claude) == claude)
        #expect(store.snapshot(for: .codex) == nil)

        await codexProvider.complete(0, with: .failure(.transport))
        await codexRefresh.value
    }

    @Test("An older success cannot replace a newer success")
    func olderSuccessAfterNewerSuccess() async {
        let old = snapshot(provider: .claude, percent: 10, time: 2_100, status: .live)
        let new = snapshot(provider: .claude, percent: 20, time: 2_200, status: .live)
        let provider = GatedUsageProvider(id: .claude)
        let store = UsageStore(providers: [provider])
        let olderRefresh = Task { await store.refresh(.claude) }
        await provider.waitUntilFetchStarted(0)
        let newerRefresh = Task { await store.refresh(.claude) }
        await provider.waitUntilFetchStarted(1)

        await provider.complete(1, with: .success(new))
        await newerRefresh.value
        await provider.complete(0, with: .success(old))
        await olderRefresh.value

        #expect(store.snapshot(for: .claude) == new)
        #expect(store.lastError(for: .claude) == nil)
    }

    @Test("An older failure cannot overwrite a newer success")
    func olderFailureAfterNewerSuccess() async {
        let new = snapshot(provider: .claude, percent: 30, time: 2_300, status: .live)
        let provider = GatedUsageProvider(id: .claude)
        let store = UsageStore(providers: [provider])
        let olderRefresh = Task { await store.refresh(.claude) }
        await provider.waitUntilFetchStarted(0)
        let newerRefresh = Task { await store.refresh(.claude) }
        await provider.waitUntilFetchStarted(1)

        await provider.complete(1, with: .success(new))
        await newerRefresh.value
        await provider.complete(0, with: .failure(.rateLimited))
        await olderRefresh.value

        #expect(store.snapshot(for: .claude) == new)
        #expect(store.lastError(for: .claude) == nil)
    }

    @Test("An older success cannot overwrite a newer failure")
    func olderSuccessAfterNewerFailure() async {
        let old = snapshot(provider: .claude, percent: 40, time: 2_400, status: .live)
        let provider = GatedUsageProvider(id: .claude)
        let store = UsageStore(providers: [provider])
        let olderRefresh = Task { await store.refresh(.claude) }
        await provider.waitUntilFetchStarted(0)
        let newerRefresh = Task { await store.refresh(.claude) }
        await provider.waitUntilFetchStarted(1)

        await provider.complete(1, with: .failure(.rateLimited))
        await newerRefresh.value
        await provider.complete(0, with: .success(old))
        await olderRefresh.value

        #expect(store.snapshot(for: .claude) == nil)
        #expect(store.lastError(for: .claude) == .rateLimited)
    }

    @Test("A provider cannot store a snapshot belonging to another provider")
    func rejectsForeignSnapshot() async {
        let valid = snapshot(provider: .claude, percent: 50, time: 2_500, status: .live)
        let foreign = snapshot(provider: .codex, percent: 60, time: 2_600, status: .live)
        let provider = StubUsageProvider(id: .claude, results: [.success(valid), .success(foreign)])
        let store = UsageStore(providers: [provider])
        await store.refresh(.claude)

        await store.refresh(.claude)

        #expect(store.snapshot(for: .claude) == valid)
        #expect(store.lastError(for: .claude) == .transport)
        #expect(store.snapshot(for: .codex) == nil)
    }

    @Test("The last provider with a duplicate ID wins")
    func duplicateProviderIDsUseLastProvider() async {
        let firstSnapshot = snapshot(provider: .claude, percent: 70, time: 2_700, status: .live)
        let lastSnapshot = snapshot(provider: .claude, percent: 80, time: 2_800, status: .live)
        let first = StubUsageProvider(id: .claude, results: [.success(firstSnapshot)])
        let last = StubUsageProvider(id: .claude, results: [.success(lastSnapshot)])
        let store = UsageStore(providers: [first, last])

        await store.refresh(.claude)

        #expect(store.snapshot(for: .claude) == lastSnapshot)
        #expect(await first.fetchCount() == 0)
        #expect(await last.fetchCount() == 1)
    }

    @Test("A failed provider reports a sanitized error and preserves all snapshots")
    func failureIsolation() async {
        let claude = snapshot(provider: .claude, percent: 30, time: 4_000, status: .live)
        let codex = snapshot(provider: .codex, percent: 80, time: 5_000, status: .live)
        let claudeProvider = StubUsageProvider(id: .claude, results: [.success(claude), .failure(.rateLimited)])
        let codexProvider = StubUsageProvider(id: .codex, results: [.success(codex)])
        let store = UsageStore(providers: [claudeProvider, codexProvider])
        await store.refreshAll()

        await store.refresh(.claude)

        #expect(store.snapshot(for: .claude) == claude)
        #expect(store.snapshot(for: .codex) == codex)
        #expect(store.lastError(for: .claude) == .rateLimited)
        #expect(!String(describing: store.lastError(for: .claude)).contains("payload"))
    }

    @Test("A later success clears only that provider's error")
    func successClearsError() async {
        let recovered = snapshot(provider: .claude, percent: 10, time: 6_000, status: .live)
        let provider = StubUsageProvider(id: .claude, results: [.failure(.transport), .success(recovered)])
        let store = UsageStore(providers: [provider])

        await store.refresh(.claude)
        #expect(store.lastError(for: .claude) == .transport)
        #expect(store.snapshot(for: .claude) == nil)

        await store.refresh(.claude)
        #expect(store.snapshot(for: .claude) == recovered)
        #expect(store.lastError(for: .claude) == nil)
    }

    @Test("Cancelling an in-flight refresh writes neither snapshot nor error")
    func cancellation() async {
        let provider = GatedUsageProvider(id: .claude)
        let store = UsageStore(providers: [provider])
        let refresh = Task { await store.refresh(.claude) }
        await provider.waitUntilFetchStarted(0)

        refresh.cancel()
        await provider.complete(0, with: .success(snapshot(provider: .claude, percent: 99, time: 7_000, status: .live)))
        await refresh.value

        #expect(store.snapshot(for: .claude) == nil)
        #expect(store.lastError(for: .claude) == nil)
    }

    private func snapshot(
        provider: ProviderID,
        percent: Double,
        time: TimeInterval,
        status: ProviderStatus
    ) -> UsageSnapshot {
        UsageSnapshot(
            provider: provider,
            windows: [WindowUsage(kind: .session, usedPercent: percent, resetsAt: Date(timeIntervalSince1970: time + 60))],
            fetchedAt: Date(timeIntervalSince1970: time),
            status: status
        )
    }
}

private enum TestProviderError: Error {
    case exhausted
}

private actor StubUsageProvider: UsageProvider {
    nonisolated let id: ProviderID
    private var results: [Result<UsageSnapshot, ProviderFetchError>]
    private var count = 0

    init(id: ProviderID, results: [Result<UsageSnapshot, ProviderFetchError>]) {
        self.id = id
        self.results = results
    }

    func fetchUsage() async throws -> UsageSnapshot {
        count += 1
        guard !results.isEmpty else { throw TestProviderError.exhausted }
        return try results.removeFirst().get()
    }

    func fetchCount() -> Int {
        count
    }
}

private actor GatedUsageProvider: UsageProvider {
    nonisolated let id: ProviderID
    private var nextRequestIndex = 0
    private var fetchContinuations: [Int: CheckedContinuation<UsageSnapshot, any Error>] = [:]
    private var startWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var startedRequests: Set<Int> = []

    init(id: ProviderID) {
        self.id = id
    }

    func fetchUsage() async throws -> UsageSnapshot {
        let requestIndex = nextRequestIndex
        nextRequestIndex += 1
        startedRequests.insert(requestIndex)
        startWaiters.removeValue(forKey: requestIndex)?.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { continuation in
            fetchContinuations[requestIndex] = continuation
        }
    }

    func waitUntilFetchStarted(_ requestIndex: Int) async {
        if startedRequests.contains(requestIndex) { return }
        await withCheckedContinuation { continuation in
            startWaiters[requestIndex, default: []].append(continuation)
        }
    }

    func complete(_ requestIndex: Int, with result: Result<UsageSnapshot, ProviderFetchError>) {
        guard let continuation = fetchContinuations.removeValue(forKey: requestIndex) else {
            Issue.record("No in-flight request at index \(requestIndex)")
            return
        }
        continuation.resume(with: result.mapError { $0 as any Error })
    }
}
