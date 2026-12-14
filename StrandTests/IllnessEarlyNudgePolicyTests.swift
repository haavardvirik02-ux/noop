import XCTest
@testable import Strand

/// Twin of the early-nudge cases in Android `IllnessAlertPolicyTest`: the "signals are creeping up"
/// notification fires only on a persisted transition into the engine's mild level, once a day, never on a
/// day the raised alert already went out, and only with the illness watch on.
final class IllnessEarlyNudgePolicyTests: XCTestCase {

    private func notify(mild: Bool = true, enabled: Bool = true, previouslyMild: Bool? = false,
                        lastEarly: String? = nil, lastRaised: String? = nil) -> Bool {
        IllnessNotifier.shouldNotifyEarly(mild: mild, enabled: enabled, previouslyMild: previouslyMild,
                                          lastEarlyDay: lastEarly, lastRaisedDay: lastRaised,
                                          today: "2026-06-10")
    }

    func testFiresOnlyOnEnteringMild() {
        XCTAssertTrue(notify())
        XCTAssertFalse(notify(previouslyMild: true))
        XCTAssertFalse(notify(mild: false))
    }

    /// No stored previous state (first run / upgrade) is unknown, not a transition.
    func testNeedsAnEstablishedPreviousState() {
        XCTAssertFalse(notify(previouslyMild: nil))
    }

    func testRespectsTheWatchToggleAndBothDayGates() {
        XCTAssertFalse(notify(enabled: false))
        XCTAssertFalse(notify(lastEarly: "2026-06-10"))
        XCTAssertFalse(notify(lastRaised: "2026-06-10"))
        XCTAssertTrue(notify(lastEarly: "2026-06-09", lastRaised: "2026-06-09"))
    }
}
