import XCTest
@testable import YaAIMeterCore

private struct FakeStore: CredentialStore {
    var creds: Result<ClaudeCredentials, Error>
    func read() throws -> ClaudeCredentials { try creds.get() }
}

final class ClaudeOAuthUsageProviderTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-05-25T22:00:00Z")!

    private func provider(store: CredentialStore) -> ClaudeOAuthUsageProvider {
        let fixedNow = now
        return ClaudeOAuthUsageProvider(session: MockURLProtocol.session(), store: store, now: { fixedNow })
    }

    private func http(_ code: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://api.anthropic.com")!, statusCode: code, httpVersion: nil, headerFields: nil)!
    }

    func test_success_returnsSnapshotWithAuthHeaders() async throws {
        var captured: URLRequest?
        MockURLProtocol.handler = { req in
            captured = req
            let body = #"{"five_hour":{"utilization":33,"resets_at":"2026-05-24T18:40:00Z"}}"#
            return (self.http(200), Data(body.utf8))
        }
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: nil))))
        let snap = try await p.fetch()
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
        XCTAssertEqual(captured?.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
        XCTAssertEqual(captured?.value(forHTTPHeaderField: "anthropic-beta"), "oauth-2025-04-20")
    }

    func test_localExpiry_throwsTokenExpiredWithoutNetwork() async {
        MockURLProtocol.handler = { _ in XCTFail("should not call network"); return (self.http(200), Data()) }
        let past = self.now.addingTimeInterval(-60)
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: past))))
        await assertThrows(p, .tokenExpired)
    }

    func test_http401_throwsTokenExpired() async {
        MockURLProtocol.handler = { _ in (self.http(401), Data("{}".utf8)) }
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: nil))))
        await assertThrows(p, .tokenExpired)
    }

    func test_errorBodyExpired_throwsTokenExpired() async {
        MockURLProtocol.handler = { _ in (self.http(200), Data(#"{"error":{"message":"expired"}}"#.utf8)) }
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: nil))))
        await assertThrows(p, .tokenExpired)
    }

    func test_notLoggedIn_propagates() async {
        let p = provider(store: FakeStore(creds: .failure(UsageError.notLoggedIn)))
        await assertThrows(p, .notLoggedIn)
    }

    private func assertThrows(_ p: ClaudeOAuthUsageProvider, _ expected: UsageError) async {
        do { _ = try await p.fetch(); XCTFail("expected throw") }
        catch { XCTAssertEqual(error as? UsageError, expected) }
    }
}
