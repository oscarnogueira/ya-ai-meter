import XCTest
@testable import YaAIMeterCore

// nonisolated free helper so closures don't capture MainActor state
private func makeSnapshot() -> UsageSnapshot {
    UsageSnapshot(fiveHour: .init(utilization: 33, resetsAt: .distantFuture),
                  sevenDay: nil, extraUsage: nil, pace: nil, fetchedAt: Date())
}

// Sendable, mutable-across-tasks flag to drive failure without capturing a `var`
private actor Flag {
    private var value: Bool
    init(_ v: Bool) { value = v }
    func set(_ v: Bool) { value = v }
    func get() -> Bool { value }
}

private struct StubProvider: UsageProvider {
    let id: ProviderID = .claude
    let result: @Sendable () async throws -> UsageSnapshot
    func fetch() async throws -> UsageSnapshot { try await result() }
}

@MainActor
final class StoreTests: XCTestCase {
    func test_refresh_success_setsLoadedState() async {
        let store = Store(provider: StubProvider { makeSnapshot() })
        await store.refresh()
        guard case .loaded(let snap) = store.state else { return XCTFail("expected loaded") }
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
    }

    func test_refresh_failure_keepsLastGoodAndSetsError() async {
        let flag = Flag(false)
        let store = Store(provider: StubProvider {
            if await flag.get() { throw UsageError.network }
            return makeSnapshot()
        })
        await store.refresh()                 // succeeds -> cache
        await flag.set(true)
        await store.refresh()                 // fails -> keep cache + error
        guard case .loaded(let snap) = store.state else { return XCTFail("expected cached loaded") }
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
        XCTAssertEqual(store.lastError, .network)
    }

    func test_refresh_tokenExpired_setsTokenExpiredState() async {
        let store = Store(provider: StubProvider { throw UsageError.tokenExpired })
        await store.refresh()
        XCTAssertEqual(store.lastError, .tokenExpired)
    }

    func test_refresh_errorClearsOnSubsequentSuccess() async {
        let flag = Flag(true)   // first call throws, second succeeds
        let store = Store(provider: StubProvider {
            if await flag.get() { throw UsageError.network }
            return makeSnapshot()
        })
        await store.refresh()                   // fails -> sets lastError
        XCTAssertEqual(store.lastError, .network)
        await flag.set(false)
        await store.refresh()                   // succeeds -> lastError cleared
        XCTAssertNil(store.lastError)
        guard case .loaded(let snap) = store.state else { return XCTFail("expected loaded") }
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
    }
}
