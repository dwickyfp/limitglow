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
        let codex = snapshot(provider: .codex, percent: 70, time: 3_000, status: .stale)
        let claudeProvider = GatedUsageProvider(id: .claude)
        let codexProvider = GatedUsageProvider(id: .codex)
        let store = UsageStore(providers: [claudeProvider, codexProvider])
        let refresh = Task { await store.refreshAll() }
        await claudeProvider.waitUntilFetchStarted()
        await codexProvider.waitUntilFetchStarted()

        await claudeProvider.complete(with: .success(claude))
        await Task.yield()

        #expect(store.snapshot(for: .claude) == claude)
        #expect(store.snapshot(for: .codex) == nil)

        await codexProvider.complete(with: .success(codex))
        await refresh.value
        #expect(store.snapshot(for: .claude) == claude)
        #expect(store.snapshot(for: .codex) == codex)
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
        await provider.waitUntilFetchStarted()

        refresh.cancel()
        await provider.complete(with: .success(snapshot(provider: .claude, percent: 99, time: 7_000, status: .live)))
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

private actor StubUsageProvider: UsageProvider {
    nonisolated let id: ProviderID
    private var results: [Result<UsageSnapshot, ProviderFetchError>]

    init(id: ProviderID, results: [Result<UsageSnapshot, ProviderFetchError>]) {
        self.id = id
        self.results = results
    }

    func fetchUsage() async throws -> UsageSnapshot {
        try results.removeFirst().get()
    }
}

private actor GatedUsageProvider: UsageProvider {
    nonisolated let id: ProviderID
    private var fetchContinuation: CheckedContinuation<UsageSnapshot, any Error>?
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var started = false

    init(id: ProviderID) {
        self.id = id
    }

    func fetchUsage() async throws -> UsageSnapshot {
        started = true
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { continuation in
            fetchContinuation = continuation
        }
    }

    func waitUntilFetchStarted() async {
        if started { return }
        await withCheckedContinuation { continuation in
            startWaiters.append(continuation)
        }
    }

    func complete(with result: Result<UsageSnapshot, ProviderFetchError>) {
        let continuation = fetchContinuation
        fetchContinuation = nil
        continuation?.resume(with: result.mapError { $0 as any Error })
    }
}
