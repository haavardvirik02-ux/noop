import XCTest
@testable import StrandAnalytics

/// Twin of the Android `AlcoholReadinessTest` — identical fixtures and expected outputs (parity guard).
final class AlcoholReadinessTests: XCTestCase {

    // MARK: - Fixtures

    /// Day key for night `i` (1-based) of a run starting 2026-01-01.
    private func day(_ i: Int) -> String { CorrelationEngine.shiftDay("2026-01-01", by: i - 1)! }

    /// `count` nights; HRV/RHR from the closures (default: a steady 60 ms / 56 bpm).
    private func nights(_ count: Int, hrv: (Int) -> Double? = { _ in 60 },
                        rhr: (Int) -> Double? = { _ in 56 }) -> [AlcoholRecovery.Night] {
        (1...count).map { AlcoholRecovery.Night(day: day($0), hrv: hrv($0), restingHR: rhr($0)) }
    }

    // MARK: - Alcohol question matching

    func testAlcoholQuestionMatchesAlcoholOnly() {
        XCTAssertTrue(AlcoholRecovery.isAlcoholQuestion("Any alcohol?"))
        XCTAssertTrue(AlcoholRecovery.isAlcoholQuestion("Did you have any ALCOHOLIC drinks?"))
        XCTAssertFalse(AlcoholRecovery.isAlcoholQuestion("Drink enough water?"))
        XCTAssertFalse(AlcoholRecovery.isAlcoholQuestion("Caffeine"))
    }

    // MARK: - Recovery episodes

    func testRecoveryEpisodesAndPersonalSummary() {
        // Drinks on 20 (1 night to recover), 35 (2 nights), 50 (no measurable hit).
        let ns = nights(60, hrv: { i in
            switch i { case 21, 36, 37: return 50; case 51: return 59; default: return 60 }
        }, rhr: { i in
            switch i { case 21, 36, 37: return 62; case 51: return 56.5; default: return 56 }
        })
        let r = AlcoholRecovery.evaluate(nights: ns, drinkDays: [day(20), day(35), day(50)])
        XCTAssertEqual(r.episodes.map(\.drinkDay), [day(50), day(35), day(20)])
        XCTAssertEqual(r.episodes.map(\.nightsToRecover), [0, 2, 1])
        XCTAssertEqual(r.episodes.map(\.outcome), [.recovered, .recovered, .recovered])
        XCTAssertEqual(r.typicalNightsToRecover, 1.0)
        XCTAssertEqual(r.averageHRVChangePct!, -11.666666666666666, accuracy: 1e-9)
        XCTAssertEqual(r.averageRestingHRChange!, 4.166666666666667, accuracy: 1e-9)
        XCTAssertNil(r.current)
    }

    func testInterruptedNotWithinWindowAndInsufficient() {
        // 20 & 21 back to back (20 is interrupted); 40 stays off for 4+ nights; 3 has no baseline.
        let ns = nights(50, hrv: { i in (21...22).contains(i) || (41...45).contains(i) ? 48 : 60 })
        let r = AlcoholRecovery.evaluate(nights: ns, drinkDays: [day(3), day(20), day(21), day(40)])
        let byDay = Dictionary(uniqueKeysWithValues: r.episodes.map { ($0.drinkDay, $0) })
        XCTAssertEqual(byDay[day(20)]?.outcome, .interrupted)
        XCTAssertEqual(byDay[day(21)]?.outcome, .recovered)
        XCTAssertEqual(byDay[day(21)]?.nightsToRecover, 1)
        XCTAssertEqual(byDay[day(40)]?.outcome, .notWithinWindow)
        XCTAssertNil(byDay[day(3)], "insufficient-data episodes are not reported")
        XCTAssertNil(r.typicalNightsToRecover, "needs three recovered episodes")
    }

    // MARK: - Readiness score

    func testSteadyMorningIsReady() {
        let r = AlcoholReadiness.evaluate(nights: nights(30), drinkDays: [], illnessBand: .low)
        XCTAssertEqual(r.score, 100)
        XCTAssertEqual(r.level, .ready)
        XCTAssertEqual(r.reasons, [])
    }

    func testMorningAfterDrinkingIsStillRecovering() {
        // Drank on 29; this morning (30) HRV and resting HR are still off.
        let ns = nights(30, hrv: { $0 == 30 ? 50 : 60 }, rhr: { $0 == 30 ? 62 : 56 })
        let r = AlcoholReadiness.evaluate(nights: ns, drinkDays: [day(29)], illnessBand: .low)
        XCTAssertEqual(r.score, 50)
        XCTAssertEqual(r.level, .goEasy)
        XCTAssertEqual(r.reasons, [.stillRecovering, .recentDrinking(count: 1)])
    }

    func testIllnessAndOffVitalsSaySkip() {
        let ns = nights(30, hrv: { $0 == 30 ? 55 : 60 }, rhr: { $0 == 30 ? 59 : 56 })
        let r = AlcoholReadiness.evaluate(nights: ns, drinkDays: [], illnessBand: .elevated)
        XCTAssertEqual(r.score, 10)
        XCTAssertEqual(r.level, .skip)
        XCTAssertEqual(r.reasons, [.illnessElevated, .hrvVeryLow, .restingHRVeryHigh])
    }

    func testSlightlyLowHRVStillReady() {
        let ns = nights(30, hrv: { $0 == 30 ? 57.5 : 60 })
        let r = AlcoholReadiness.evaluate(nights: ns, drinkDays: [], illnessBand: .low)
        XCTAssertEqual(r.score, 80)
        XCTAssertEqual(r.level, .ready)
        XCTAssertEqual(r.reasons, [.hrvLow])
    }

    /// Regression: excluding too many nights after each drink starved a regular drinker's baseline, so
    /// the score never left "learning". Drinking every third night must still produce a score.
    func testFrequentDrinkerStillGetsAScore() {
        let drinks = Set(stride(from: 3, through: 27, by: 3).map { day($0) })
        let r = AlcoholReadiness.evaluate(nights: nights(30), drinkDays: drinks, illnessBand: .low)
        XCTAssertEqual(r.score, 90)
        XCTAssertEqual(r.level, .ready)
        XCTAssertEqual(r.reasons, [.recentDrinking(count: 1)])
    }

    func testLearningHasNoScore() {
        XCTAssertNil(AlcoholReadiness.evaluate(nights: nights(5), drinkDays: [], illnessBand: .low).score)
        XCTAssertNil(AlcoholReadiness.evaluate(nights: [], drinkDays: [], illnessBand: nil).score)
    }

    /// A still-learning illness score must not hold drink readiness back; it just adds no penalty.
    func testLearningIllnessScoreDoesNotBlockReadiness() {
        let r = AlcoholReadiness.evaluate(nights: nights(10), drinkDays: [], illnessBand: .learning)
        XCTAssertEqual(r.score, 100)
        XCTAssertEqual(r.level, .ready)
        XCTAssertEqual(r.reasons, [])
    }

    func testBandBoundaries() {
        XCTAssertEqual(AlcoholReadiness.level(for: 70), .ready)
        XCTAssertEqual(AlcoholReadiness.level(for: 69), .goEasy)
        XCTAssertEqual(AlcoholReadiness.level(for: 40), .goEasy)
        XCTAssertEqual(AlcoholReadiness.level(for: 39), .skip)
    }
}
