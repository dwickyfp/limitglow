import Observation

@MainActor
@Observable
public final class UsageStore {
    private let providers: [ProviderID: any UsageProvider]
    private var snapshots: [ProviderID: UsageSnapshot] = [:]
    private var errors: [ProviderID: ProviderFetchError] = [:]

    public init(providers: [any UsageProvider]) {
        self.providers = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, $0) })
    }

    public func snapshot(for provider: ProviderID) -> UsageSnapshot? {
        snapshots[provider]
    }

    public func lastError(for provider: ProviderID) -> ProviderFetchError? {
        errors[provider]
    }

    public func refresh(_ provider: ProviderID) async {
        guard let usageProvider = providers[provider] else { return }
        do {
            let snapshot = try await usageProvider.fetchUsage()
            guard !Task.isCancelled else { return }
            snapshots[provider] = snapshot
            errors[provider] = nil
        } catch let error as ProviderFetchError {
            guard !Task.isCancelled else { return }
            errors[provider] = error
        } catch {
            guard !Task.isCancelled else { return }
            errors[provider] = .transport
        }
    }

    public func refreshAll() async {
        await withTaskGroup(of: Void.self) { group in
            for provider in providers.keys {
                group.addTask { await self.refresh(provider) }
            }
        }
    }
}
