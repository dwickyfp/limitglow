import LimitGlowCore
import SwiftUI

struct ExpandedView: View {
    let store: UsageStore
    let collapse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Usage")
                    .font(.headline)
                Spacer()
                Button(action: collapse) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Collapse")
            }

            ForEach(ProviderID.allCases, id: \.self) { provider in
                ProviderUsageView(
                    provider: provider,
                    snapshot: store.snapshot(for: provider),
                    error: store.lastError(for: provider)
                )
            }
        }
        .padding(20)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }
}

private struct ProviderUsageView: View {
    let provider: ProviderID
    let snapshot: UsageSnapshot?
    let error: ProviderFetchError?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(provider.rawValue.capitalized)
                .font(.subheadline.weight(.semibold))

            if let snapshot {
                Text(statusText(snapshot.status))
                    .font(.caption)
                    .foregroundStyle(statusColor(snapshot.status))
                if snapshot.windows.isEmpty {
                    Text("No usage data available")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(snapshot.windows, id: \.kind) { window in
                        HStack {
                            Text(window.kind.rawValue.capitalized)
                            Spacer()
                            Text("\(window.usedPercent, format: .number.precision(.fractionLength(0...1)))% used")
                        }
                        .font(.callout)
                    }
                }
            } else if let error {
                Text(errorText(error))
                    .foregroundStyle(.red)
            } else {
                Text("No usage data yet")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func statusText(_ status: ProviderStatus) -> String {
        switch status {
        case .live: "Live"
        case .stale: "Stale"
        case .unavailable: "Unavailable"
        case let .error(message): "Error: \(message)"
        }
    }

    private func statusColor(_ status: ProviderStatus) -> Color {
        switch status {
        case .live: .green
        case .stale: .orange
        case .unavailable: .secondary
        case .error: .red
        }
    }

    private func errorText(_ error: ProviderFetchError) -> String {
        switch error {
        case .rateLimited: "Rate limited"
        case .transport: "Unable to load usage"
        }
    }
}
