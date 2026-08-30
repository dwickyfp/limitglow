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

}
