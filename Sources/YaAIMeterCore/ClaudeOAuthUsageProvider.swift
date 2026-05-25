import Foundation

public struct ClaudeOAuthUsageProvider: UsageProvider {
    public let id: ProviderID = .claude
    private let session: URLSession
    private let store: CredentialStore
    private let now: @Sendable () -> Date
    private let paceThreshold: @Sendable () -> Double
    private let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    public init(session: URLSession = .shared,
                store: CredentialStore = KeychainCredentialStore(),
                now: @escaping @Sendable () -> Date = { Date() },
                paceThreshold: @escaping @Sendable () -> Double = {
                    let v = UserDefaults.standard.double(forKey: "paceThreshold")
                    return v > 0 ? v : 5
                }) {
        self.session = session
        self.store = store
        self.now = now
        self.paceThreshold = paceThreshold
    }

    public func fetch() async throws -> UsageSnapshot {
        let creds = try store.read()
        if let exp = creds.expiresAt, exp <= now() { throw UsageError.tokenExpired }

        var request = URLRequest(url: endpoint)
        request.setValue("Bearer \(creds.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("claude-code/2.0.32", forHTTPHeaderField: "User-Agent")

        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch { throw UsageError.network }

        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 { throw UsageError.tokenExpired }
            guard (200..<300).contains(http.statusCode) else { throw UsageError.network }
        }

        let parsed = try UsageResponse.decode(data)
        if parsed.indicatesExpiredToken { throw UsageError.tokenExpired }
        return parsed.toSnapshot(now: now(), paceThreshold: paceThreshold())
    }
}
