import Foundation

// AlcoholReadiness.swift — "how ready is my body for a drink tonight?" as a 0–100 score with three bands
// (ready / go easy / skip tonight) and the reasons behind it. Pure, deterministic, DB-free.
//
// Each input is one the literature supports as making alcohol cost more:
//   • already-suppressed HRV / raised resting HR this morning vs the user's own baseline (alcohol pushes
//     both the same way — Pietilä et al. 2018, JMIR Mental Health 5(1):e23);
//   • an elevated illness score (the same four-signal strain pattern IllnessSignalEngine reads);
//   • still not back to normal after the last drinking night (AlcoholRecovery, measured per user);
//   • several recent drinking nights stacking up.
// HOW MUCH each one lowers the score is a transparent rule of thumb, not a validated model — no published
// study defines a "ready to drink" score. The surface says so and always lists the reasons.
//
// WELLNESS ONLY — an observation about the user's own numbers, never medical advice or a safe-amount claim.
//
// Kotlin twin: android/app/src/main/java/com/noop/analytics/AlcoholReadiness.kt (pinned by test).
public enum AlcoholReadiness {

    // MARK: - Tuning constants (pinned by test; mirror the Kotlin twin exactly)

    /// Score at/above which the band is "ready"; below `goEasyFloor` it is "skip tonight".
    public static let readyThreshold = 70
    public static let goEasyFloor = 40

    /// Points removed per reason.
    public static let stillRecoveringPenalty = 40
    public static let illnessHighPenalty = 60
    public static let illnessElevatedPenalty = 35
    public static let hrvLowPenalty = 20
    public static let hrvVeryLowPenalty = 30
    public static let restingHRHighPenalty = 15
    public static let restingHRVeryHighPenalty = 25
    public static let recentDrinkPenalty = 10

    /// |z| at which this morning's HRV / resting HR counts as "off" and "well off" vs the user's baseline.
    public static let offZ = 1.0
    public static let wellOffZ = 2.0
    /// How many journal days before today count as "recent drinking".
    public static let recentDrinkDays = 3

    public enum Level: String, Equatable, Sendable, Codable {
        case ready, goEasy, skip
    }

    /// Why the score is what it is, in the order the penalties are applied.
    public enum Reason: Equatable, Sendable {
        case stillRecovering
        case illnessHigh
        case illnessElevated
        case hrvLow
        case hrvVeryLow
        case restingHRHigh
        case restingHRVeryHigh
        /// Drinking logged on this many of the last `recentDrinkDays` days.
        case recentDrinking(count: Int)
    }

    public struct Result: Equatable, Sendable {
        /// 0–100, higher = more ready. nil while the baseline is still being learned.
        public let score: Int?
        public let level: Level?
        public let reasons: [Reason]
        /// The user's own median nights-to-recover after drinking, when there is enough history.
        public let typicalNightsToRecover: Double?
    }

    public static func level(for score: Int) -> Level {
        if score >= readyThreshold { return .ready }
        if score >= goEasyFloor { return .goEasy }
        return .skip
    }

    // MARK: - Evaluate

    /// `nights` oldest → newest, the newest being this morning's wake-day. `drinkDays` are journal days
    /// with alcohol logged. `illnessBand` is today's IllnessScoreTrend band (nil = no evaluation).
    public static func evaluate(nights: [AlcoholRecovery.Night], drinkDays: Set<String>,
                                illnessBand: IllnessScoreTrend.Band?) -> Result {
        let recovery = AlcoholRecovery.evaluate(nights: nights, drinkDays: drinkDays)
        guard let today = nights.last else {
            return Result(score: nil, level: nil, reasons: [],
                          typicalNightsToRecover: recovery.typicalNightsToRecover)
        }

        // This morning vs the clean baseline before it (alcohol-affected nights excluded, as in recovery).
        let affected = AlcoholRecovery.excludedNights(drinkDays)
        var byDay: [String: AlcoholRecovery.Night] = [:]
        for n in nights { byDay[n.day] = n }
        var hrvBase: [Double] = []
        var rhrBase: [Double] = []
        for k in 1...AlcoholRecovery.baselineNights {
            guard let day = CorrelationEngine.shiftDay(today.day, by: -k),
                  !affected.contains(day), let n = byDay[day] else { continue }
            if let v = n.hrv { hrvBase.append(v) }
            if let v = n.restingHR { rhrBase.append(v) }
        }
        let hrvStats = hrvBase.count >= AlcoholRecovery.minBaselineNights
            ? AlcoholRecovery.stats(hrvBase, floor: AlcoholRecovery.hrvSDFloor) : nil
        let rhrStats = rhrBase.count >= AlcoholRecovery.minBaselineNights
            ? AlcoholRecovery.stats(rhrBase, floor: AlcoholRecovery.rhrSDFloor) : nil

        // Learning: without either baseline there is no honest read of "this morning vs normal". A still-
        // learning illness score does NOT block this — it just contributes nothing until it is ready, so
        // drink readiness appears after ~a week instead of waiting the illness score's ~2.5 weeks.
        guard hrvStats != nil || rhrStats != nil else {
            return Result(score: nil, level: nil, reasons: [],
                          typicalNightsToRecover: recovery.typicalNightsToRecover)
        }

        var score = 100
        var reasons: [Reason] = []

        if recovery.current != nil {
            score -= stillRecoveringPenalty; reasons.append(.stillRecovering)
        }
        switch illnessBand {
        case .high?:
            score -= illnessHighPenalty; reasons.append(.illnessHigh)
        case .elevated?:
            score -= illnessElevatedPenalty; reasons.append(.illnessElevated)
        default: break
        }
        // "Still recovering" already IS this morning's HRV / resting HR being off after drinking, so the
        // two vitals penalties apply only when it isn't — one hangover is not counted twice.
        let stillRecovering = recovery.current != nil
        if !stillRecovering, let s = hrvStats, let v = today.hrv {
            let z = (v - s.mean) / s.sd
            if z <= -wellOffZ { score -= hrvVeryLowPenalty; reasons.append(.hrvVeryLow) }
            else if z <= -offZ { score -= hrvLowPenalty; reasons.append(.hrvLow) }
        }
        if !stillRecovering, let s = rhrStats, let v = today.restingHR {
            let z = (v - s.mean) / s.sd
            if z >= wellOffZ { score -= restingHRVeryHighPenalty; reasons.append(.restingHRVeryHigh) }
            else if z >= offZ { score -= restingHRHighPenalty; reasons.append(.restingHRHigh) }
        }
        var recent = 0
        for k in 1...recentDrinkDays {
            if let day = CorrelationEngine.shiftDay(today.day, by: -k), drinkDays.contains(day) { recent += 1 }
        }
        if recent > 0 {
            score -= recentDrinkPenalty * recent; reasons.append(.recentDrinking(count: recent))
        }

        let clamped = max(0, min(100, score))
        return Result(score: clamped, level: level(for: clamped), reasons: reasons,
                      typicalNightsToRecover: recovery.typicalNightsToRecover)
    }
}
