import XCTest
@testable import YaAIMeterCore

final class PaceTests: XCTestCase {
    private let week: TimeInterval = 604_800

    // resets in `remaining` seconds => windowStart = now - (week - remaining)
    private func now(fractionElapsed f: Double, reset: Date) -> Date {
        reset.addingTimeInterval(-week + f * week)
    }

    func test_nil_whenBeforeFivePercentElapsed() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(computePace(sevenDayUtilization: 50, resetsAt: reset, now: now(fractionElapsed: 0.04, reset: reset)))
    }

    func test_nil_whenAfterNinetyFivePercentElapsed() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(computePace(sevenDayUtilization: 50, resetsAt: reset, now: now(fractionElapsed: 0.96, reset: reset)))
    }

    func test_onTrack_whenWithinFivePoints() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(computePace(sevenDayUtilization: 52, resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset)), .onTrack)
    }

    func test_ahead_whenDiffOverFive() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(computePace(sevenDayUtilization: 70, resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset)), .ahead(20))
    }

    func test_headroom_whenDiffUnderMinusFive() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(computePace(sevenDayUtilization: 30, resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset)), .headroom(20))
    }
}
