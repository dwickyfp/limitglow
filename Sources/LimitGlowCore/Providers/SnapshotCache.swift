import Foundation

public actor SnapshotCache {
    private let staleThreshold: TimeInterval
    private var cachedSnapshot: UsageSnapshot?

    public init(staleThreshold: TimeInterval) {
        self.staleThreshold = staleThreshold
    }

    public func storeLastGood(_ snapshot: UsageSnapshot) {
        guard snapshot.status == .live else {
            return
        }
        cachedSnapshot = snapshot
    }

    public func snapshot(at currentDate: Date) -> UsageSnapshot? {
        guard let cachedSnapshot else {
            return nil
        }
        guard currentDate.timeIntervalSince(cachedSnapshot.fetchedAt) > staleThreshold else {
            return cachedSnapshot
        }
        return UsageSnapshot(
            provider: cachedSnapshot.provider,
            windows: cachedSnapshot.windows,
            fetchedAt: cachedSnapshot.fetchedAt,
            status: .stale
        )
    }
}
