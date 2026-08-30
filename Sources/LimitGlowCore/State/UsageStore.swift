import Observation

@MainActor
@Observable
public final class UsageStore {
    private let providers: [ProviderID: any UsageProvider]
    private var snapshots: [ProviderID: UsageSnapshot] = [:]
    private var errors: [ProviderID: ProviderFetchError] = [:]
    private var generations: [ProviderID: UInt] = [:]

    public init(providers: [any UsageProvider]) {
        var providersByID: [ProviderID: any UsageProvider] = [:]
        for provider in providers {
            providersByID[provider.id] = provider
        }
        self.providers = providersByID
    }

    public func snapshot(for provider: ProviderID) -> UsageSnapshot? {
        snapshots[provider]
    }

    public func lastError(for provider: ProviderID) -> ProviderFetchError? {
        errors[provider]
    }

    public func refresh(_ provider: ProviderID) async {
        guard let usageProvider = providers[provider] else { return }
        let generation = generations[provider, default: 0] &+ 1
        generations[provider] = generation

        do {
            let snapshot = try await usageProvider.fetchUsage()
            guard owns(generation, for: provider) else { return }
            guard snapshot.provider == provider else {
                errors[provider] = .transport
                return
            }
            snapshots[provider] = snapshot
            errors[provider] = nil
        } catch let error as ProviderFetchError {
            guard owns(generation, for: provider) else { return }
            errors[provider] = error
        } catch {
            guard owns(generation, for: provider) else { return }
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

    private func owns(_ generation: UInt, for provider: ProviderID) -> Bool {
        !Task.isCancelled && generations[provider] == generation
    }
}
