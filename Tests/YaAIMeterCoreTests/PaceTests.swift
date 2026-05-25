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

    func test_onTrack_atExactBoundariesPlusFiveAndMinusFive() {
        // At 50% elapsed, expected utilization is 50.
        // diff == +5 (utilization 55) and diff == -5 (utilization 45) must both be .onTrack
        // because computePace uses strict > 5 / < -5 comparisons.
        let reset = Date(timeIntervalSince1970: 1_000_000)
        let n = now(fractionElapsed: 0.5, reset: reset)
        XCTAssertEqual(computePace(sevenDayUtilization: 55, resetsAt: reset, now: n), .onTrack)
        XCTAssertEqual(computePace(sevenDayUtilization: 45, resetsAt: reset, now: n), .onTrack)
    }

    func test_expectedWeeklyUtilization_tracksElapsedFraction() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(expectedWeeklyUtilization(resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset)), 50, accuracy: 0.001)
        XCTAssertEqual(expectedWeeklyUtilization(resetsAt: reset, now: now(fractionElapsed: 0.25, reset: reset)), 25, accuracy: 0.001)
        // clamps outside the window
        XCTAssertEqual(expectedWeeklyUtilization(resetsAt: reset, now: now(fractionElapsed: -0.2, reset: reset)), 0, accuracy: 0.001)
        XCTAssertEqual(expectedWeeklyUtilization(resetsAt: reset, now: now(fractionElapsed: 1.5, reset: reset)), 100, accuracy: 0.001)
    }

    func test_customThreshold_widensOnTrackBand() {
        // At 50% elapsed (expected 50), utilization 58 => diff +8.
        // Default band (5) => ahead; widened band (10) => onTrack.
        let reset = Date(timeIntervalSince1970: 1_000_000)
        let n = now(fractionElapsed: 0.5, reset: reset)
        XCTAssertEqual(computePace(sevenDayUtilization: 58, resetsAt: reset, now: n), .ahead(8))
        XCTAssertEqual(computePace(sevenDayUtilization: 58, resetsAt: reset, now: n, threshold: 10), .onTrack)
    }
}
