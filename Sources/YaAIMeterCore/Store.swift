import Foundation
import Combine

@MainActor
public final class Store: ObservableObject {
    public enum State: Equatable {
        case idle
        case loading
        case loaded(UsageSnapshot)
    }

    @Published public private(set) var state: State = .idle
    @Published public private(set) var lastError: UsageError?

    private let provider: UsageProvider
    private var autoRefreshTask: Task<Void, Never>?

    public init(provider: UsageProvider) {
        self.provider = provider
    }

    /// Starts a background loop that refreshes regardless of UI visibility.
    /// Idempotent — calling more than once is a no-op. The interval is read fresh
    /// each iteration from `UserDefaults` key `refreshSeconds` (default 90s).
    public func startAutoRefresh() {
        guard autoRefreshTask == nil else { return }
        autoRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                let secs = UserDefaults.standard.double(forKey: "refreshSeconds")
                try? await Task.sleep(for: .seconds(secs > 0 ? secs : 90))
            }
        }
    }

    public func refresh() async {
        if case .loaded = state {} else { state = .loading }
        do {
            let snap = try await provider.fetch()
            state = .loaded(snap)
            lastError = nil
        } catch {
            lastError = (error as? UsageError) ?? .network
            // keep last good snapshot if we have one; otherwise stay idle
            if case .loading = state { state = .idle }
        }
    }
}
