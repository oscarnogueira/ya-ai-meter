import XCTest
@testable import YaAIMeterCore

final class PaceTests: XCTestCase {
    private let week = weeklyWindowLength

    // resets in `remaining` seconds => windowStart = now - (week - remaining)
    private func now(fractionElapsed f: Double, reset: Date) -> Date {
        reset.addingTimeInterval(-week + f * week)
    }

    private func pace(_ util: Double, _ frac: Double, threshold: Double = 5) -> Pace? {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        return computePace(utilization: util, resetsAt: reset, now: now(fractionElapsed: frac, reset: reset),
                           windowLength: week, threshold: threshold)
    }

    func test_nil_whenBeforeFivePercentElapsed() {
        XCTAssertNil(pace(50, 0.04))
    }

    func test_nil_whenAfterNinetyFivePercentElapsed() {
        XCTAssertNil(pace(50, 0.96))
    }

    func test_onTrack_whenWithinFivePoints() {
        XCTAssertEqual(pace(52, 0.5), .onTrack)
    }

    func test_ahead_whenDiffOverFive() {
        XCTAssertEqual(pace(70, 0.5), .ahead(20))
    }

    func test_headroom_whenDiffUnderMinusFive() {
        XCTAssertEqual(pace(30, 0.5), .headroom(20))
    }

    func test_onTrack_atExactBoundariesPlusFiveAndMinusFive() {
        // At 50% elapsed, expected utilization is 50. diff == +5 / -5 are both .onTrack
        // because computePace uses strict > / < comparisons.
        XCTAssertEqual(pace(55, 0.5), .onTrack)
        XCTAssertEqual(pace(45, 0.5), .onTrack)
    }

    func test_customThreshold_widensOnTrackBand() {
        XCTAssertEqual(pace(58, 0.5), .ahead(8))
        XCTAssertEqual(pace(58, 0.5, threshold: 10), .onTrack)
    }

    func test_worksForSessionWindow() {
        // Same logic on a 5h window: 50% elapsed, 70% used => ahead by 20.
        let reset = Date(timeIntervalSince1970: 1_000_000)
        let n = reset.addingTimeInterval(-sessionWindowLength + 0.5 * sessionWindowLength)
        XCTAssertEqual(computePace(utilization: 70, resetsAt: reset, now: n, windowLength: sessionWindowLength), .ahead(20))
    }

    func test_expectedUtilization_tracksElapsedFraction() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(expectedUtilization(resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset), windowLength: week), 50, accuracy: 0.001)
        XCTAssertEqual(expectedUtilization(resetsAt: reset, now: now(fractionElapsed: 0.25, reset: reset), windowLength: week), 25, accuracy: 0.001)
        // clamps outside the window
        XCTAssertEqual(expectedUtilization(resetsAt: reset, now: now(fractionElapsed: -0.2, reset: reset), windowLength: week), 0, accuracy: 0.001)
        XCTAssertEqual(expectedUtilization(resetsAt: reset, now: now(fractionElapsed: 1.5, reset: reset), windowLength: week), 100, accuracy: 0.001)
    }
}
