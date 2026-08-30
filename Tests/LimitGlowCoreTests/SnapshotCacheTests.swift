import Foundation
import Testing
@testable import LimitGlowCore

@Suite("SnapshotCacheTests")
struct SnapshotCacheTests {
    @Test("Empty cache is unavailable")
    func emptyCache() async {
        let cache = SnapshotCache(staleThreshold: 60)

        #expect(await cache.snapshot(at: Date(timeIntervalSince1970: 1_000)) == nil)
    }

    @Test("Fresh cached snapshot retains its original status and payload")
    func freshSnapshot() async {
        let fetchedAt = Date(timeIntervalSince1970: 1_000)
        let reset = Date(timeIntervalSince1970: 2_000)
        let snapshot = UsageSnapshot(
            provider: .claude,
            windows: [WindowUsage(kind: .session, usedPercent: 42, resetsAt: reset)],
            fetchedAt: fetchedAt,
            status: .live
        )
        let cache = SnapshotCache(staleThreshold: 60)

        await cache.storeLastGood(snapshot)

        #expect(await cache.snapshot(at: fetchedAt.addingTimeInterval(60)) == snapshot)
    }

    @Test("Snapshot becomes stale only after the threshold")
    func staleSnapshot() async {
        let fetchedAt = Date(timeIntervalSince1970: 1_000)
        let windows = [WindowUsage(kind: .weekly, usedPercent: 75, resetsAt: nil)]
        let cached = UsageSnapshot(provider: .codex, windows: windows, fetchedAt: fetchedAt, status: .live)
        let cache = SnapshotCache(staleThreshold: 60)
        await cache.storeLastGood(cached)

        let result = await cache.snapshot(at: fetchedAt.addingTimeInterval(60.001))

        #expect(result == UsageSnapshot(provider: .codex, windows: windows, fetchedAt: fetchedAt, status: .stale))
    }

    @Test("Only live snapshots can replace the last-good snapshot", arguments: [
        ProviderStatus.stale,
        ProviderStatus.unavailable,
        ProviderStatus.error("provider failed")
    ])
    func rejectsNonLiveSnapshots(status: ProviderStatus) async {
        let fetchedAt = Date(timeIntervalSince1970: 1_000)
        let live = UsageSnapshot(provider: .claude, windows: [], fetchedAt: fetchedAt, status: .live)
        let rejected = UsageSnapshot(
            provider: .codex,
            windows: [WindowUsage(kind: .weekly, usedPercent: 90, resetsAt: nil)],
            fetchedAt: fetchedAt.addingTimeInterval(10),
            status: status
        )
        let cache = SnapshotCache(staleThreshold: 60)
        await cache.storeLastGood(live)

        await cache.storeLastGood(rejected)

        #expect(await cache.snapshot(at: fetchedAt.addingTimeInterval(20)) == live)
    }

    @Test("Non-live snapshots cannot populate an empty cache", arguments: [
        ProviderStatus.stale,
        ProviderStatus.unavailable,
        ProviderStatus.error("provider failed")
    ])
    func rejectsNonLiveSnapshotsFromEmptyCache(status: ProviderStatus) async {
        let cache = SnapshotCache(staleThreshold: 60)
        let snapshot = UsageSnapshot(
            provider: .claude,
            windows: [],
            fetchedAt: Date(timeIntervalSince1970: 1_000),
            status: status
        )

        await cache.storeLastGood(snapshot)

        #expect(await cache.snapshot(at: Date(timeIntervalSince1970: 1_010)) == nil)
    }

    @Test("Clock reversal keeps a future-fetched snapshot live")
    func clockReversal() async {
        let fetchedAt = Date(timeIntervalSince1970: 1_000)
        let live = UsageSnapshot(provider: .claude, windows: [], fetchedAt: fetchedAt, status: .live)
        let cache = SnapshotCache(staleThreshold: 60)
        await cache.storeLastGood(live)

        #expect(await cache.snapshot(at: fetchedAt.addingTimeInterval(-600)) == live)
    }

    @Test("Repeated live stores replace the prior last-good snapshot")
    func repeatedStores() async {
        let first = UsageSnapshot(
            provider: .claude,
            windows: [],
            fetchedAt: Date(timeIntervalSince1970: 1_000),
            status: .live
        )
        let second = UsageSnapshot(
            provider: .codex,
            windows: [WindowUsage(kind: .session, usedPercent: 20, resetsAt: nil)],
            fetchedAt: Date(timeIntervalSince1970: 1_010),
            status: .live
        )
        let cache = SnapshotCache(staleThreshold: 60)

        await cache.storeLastGood(first)
        await cache.storeLastGood(second)

        #expect(await cache.snapshot(at: Date(timeIntervalSince1970: 1_020)) == second)
    }

}
