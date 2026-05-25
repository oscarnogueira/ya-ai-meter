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

    public init(provider: UsageProvider) {
        self.provider = provider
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
