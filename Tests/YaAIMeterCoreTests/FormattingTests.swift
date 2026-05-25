import XCTest
@testable import YaAIMeterCore

final class FormattingTests: XCTestCase {
    func test_remainingPercent_roundsToInt() {
        XCTAssertEqual(sessionRemaining(utilization: 33.4), 67)
        XCTAssertEqual(sessionRemaining(utilization: 0), 100)
        XCTAssertEqual(sessionRemaining(utilization: 100), 0)
    }

    func test_color_buckets_byRemaining() {
        XCTAssertEqual(usageColor(remaining: 50), .green)   // >= 50 green
        XCTAssertEqual(usageColor(remaining: 49.9), .yellow)
        XCTAssertEqual(usageColor(remaining: 20), .yellow)  // 20..<50 yellow
        XCTAssertEqual(usageColor(remaining: 19.9), .red)   // < 20 red
    }

    func test_countdown_formatsHoursAndMinutes() {
        XCTAssertEqual(countdownString(seconds: 2 * 3600 + 14 * 60), "2h14")
        XCTAssertEqual(countdownString(seconds: 3 * 86400 + 4 * 3600), "3d 4h")
        XCTAssertEqual(countdownString(seconds: -10), "now")
    }
}
