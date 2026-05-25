import XCTest
@testable import YaAIMeterCore

final class UsageResponseMappingTests: XCTestCase {
    private func load(_ name: String) throws -> Data {
        let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")!
        return try Data(contentsOf: url)
    }

    private let fixedNow = ISO8601DateFormatter().date(from: "2026-05-25T22:00:00Z")!

    func test_normal_mapsAllSections() throws {
        let snap = try UsageResponse.decode(try load("normal")).toSnapshot(now: fixedNow)
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
        XCTAssertEqual(snap.sevenDay?.utilization, 81)
        XCTAssertEqual(snap.extraUsage?.used, 12.40)
        XCTAssertEqual(snap.extraUsage?.limit, 50.0)
        XCTAssertEqual(snap.extraUsage?.currency, "BRL")
        XCTAssertNotNil(snap.pace)   // ~79% elapsed, within guard => pace computed
    }

    func test_extraDisabled_yieldsNilExtra() throws {
        let snap = try UsageResponse.decode(try load("extra_disabled")).toSnapshot(now: fixedNow)
        XCTAssertNil(snap.extraUsage)
    }

    func test_extraEnabledNoLimit_yieldsNilLimit() throws {
        let snap = try UsageResponse.decode(try load("extra_no_limit")).toSnapshot(now: fixedNow)
        XCTAssertEqual(snap.extraUsage?.used, 3.50)
        XCTAssertNil(snap.extraUsage?.limit)
    }

    func test_extraNullUtilization_derivedFromUsedAndLimit() throws {
        // The live payload sends utilization: null with a limit present.
        let json = #"{"extra_usage":{"is_enabled":true,"monthly_limit":1000,"used_credits":250,"utilization":null,"currency":"USD"}}"#
        let snap = try UsageResponse.decode(Data(json.utf8)).toSnapshot(now: fixedNow)
        XCTAssertEqual(snap.extraUsage?.used, 2.5)
        XCTAssertEqual(snap.extraUsage?.limit, 10.0)
        XCTAssertEqual(snap.extraUsage?.utilization ?? -1, 25, accuracy: 0.001)
        XCTAssertEqual(snap.extraUsage?.currency, "USD")
    }

    func test_missingSevenDay_yieldsNilWindowAndNilPace() throws {
        let snap = try UsageResponse.decode(try load("missing_seven_day")).toSnapshot(now: fixedNow)
        XCTAssertNil(snap.sevenDay)
        XCTAssertNil(snap.pace)
        XCTAssertNotNil(snap.fiveHour)
    }

    func test_nullResetsAt_yieldsNilWindow() throws {
        let snap = try UsageResponse.decode(try load("null_resets_at")).toSnapshot(now: fixedNow)
        XCTAssertNil(snap.fiveHour)        // resets_at null => window dropped
        XCTAssertNotNil(snap.sevenDay)     // sibling window still maps
    }

    func test_errorBody_isDetected() throws {
        let resp = try UsageResponse.decode(try load("error_expired"))
        XCTAssertTrue(resp.indicatesExpiredToken)
    }

    func test_malformedBody_throwsBadResponse() {
        XCTAssertThrowsError(try UsageResponse.decode(Data("not json".utf8))) { error in
            XCTAssertEqual(error as? UsageError, .badResponse)
        }
    }
}
