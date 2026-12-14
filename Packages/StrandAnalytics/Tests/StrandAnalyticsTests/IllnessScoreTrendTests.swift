import XCTest
@testable import StrandAnalytics

/// Twin of the Android `IllnessScoreTrendTest` — identical inputs and expected outputs (parity guard).
final class IllnessScoreTrendTests: XCTestCase {

    func testDisplayScoreClampsAndRoundsHalfUp() {
        XCTAssertEqual(IllnessScoreTrend.displayScore(-3), 0)
        XCTAssertEqual(IllnessScoreTrend.displayScore(0), 0)
        XCTAssertEqual(IllnessScoreTrend.displayScore(24.4), 24)
        XCTAssertEqual(IllnessScoreTrend.displayScore(24.5), 25)
        XCTAssertEqual(IllnessScoreTrend.displayScore(49.5), 50)
        XCTAssertEqual(IllnessScoreTrend.displayScore(131), 100)
    }

    func testBandFollowsEngineThresholds() {
        XCTAssertEqual(IllnessScoreTrend.band(score: 0, baselineTrusted: true), .low)
        XCTAssertEqual(IllnessScoreTrend.band(score: 24.9, baselineTrusted: true), .low)
        XCTAssertEqual(IllnessScoreTrend.band(score: 25, baselineTrusted: true), .elevated)
        XCTAssertEqual(IllnessScoreTrend.band(score: 49.9, baselineTrusted: true), .elevated)
        XCTAssertEqual(IllnessScoreTrend.band(score: 50, baselineTrusted: true), .high)
        XCTAssertEqual(IllnessScoreTrend.band(score: 90, baselineTrusted: false), .learning)
    }

    func testDirectionComparesTodayWithRecentAverage() {
        // Reference = mean of the 3 preceding present days (10, 12, 14 → 12).
        XCTAssertEqual(IllnessScoreTrend.direction([0, 10, 12, 14, 22]), .rising)
        XCTAssertEqual(IllnessScoreTrend.direction([0, 10, 12, 14, 21.9]), .steady)
        XCTAssertEqual(IllnessScoreTrend.direction([0, 10, 12, 14, 2]), .falling)
        XCTAssertEqual(IllnessScoreTrend.direction([30, 30, 30]), .steady)
    }

    func testDirectionSkipsMissingDaysAndNeedsAReference() {
        XCTAssertEqual(IllnessScoreTrend.direction([5, nil, nil, 20]), .rising)
        XCTAssertNil(IllnessScoreTrend.direction([10, 20, nil]))
        XCTAssertNil(IllnessScoreTrend.direction([nil, nil, 40]))
        XCTAssertNil(IllnessScoreTrend.direction([40]))
        XCTAssertNil(IllnessScoreTrend.direction([]))
    }
}
