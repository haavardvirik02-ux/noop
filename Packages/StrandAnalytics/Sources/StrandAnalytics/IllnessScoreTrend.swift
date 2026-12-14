import Foundation

// IllnessScoreTrend.swift — presentation helpers for the always-visible illness score card.
// Pure, deterministic, DB-free.
//
// The IllnessSignalEngine already computes a 0–100 composite anomaly score every day, but it was only ever
// shown indirectly (a banner at "raised", a card at "mild" and up). Surfacing the NUMBER and how it has
// moved over the last week lets the user notice signals creeping up and take it easy BEFORE the engine
// would raise. This file only buckets and trends the engine's score — it never re-scores, and never gates
// the engine's own levels or notifications.
//
// WELLNESS ONLY — APPROXIMATE, NOT A DIAGNOSIS. The score is "how far your recovery signals sit from your
// own baseline, in the illness-like direction", not a probability of being ill.
//
// Kotlin twin: android/app/src/main/java/com/noop/analytics/IllnessScoreTrend.kt (pinned by test).
public enum IllnessScoreTrend {

    /// How many days the trend covers (today included).
    public static let window = 7
    /// A change of at least this many points between today and the recent average reads as a trend.
    public static let directionDelta: Double = 10.0
    /// How many of the preceding days are averaged as the "recent" reference for the direction.
    public static let directionLookback = 3

    /// Coarse, user-facing bucket for a score. Thresholds are the engine's own mild/raise thresholds, so
    /// the card's band and the engine's level always agree on where "elevated" and "high" begin.
    public enum Band: String, Equatable, Sendable, Codable {
        /// The personal baseline isn't trusted yet; the number is not meaningful.
        case learning
        /// Below the engine's mild threshold.
        case low
        /// At/above mild, below raise.
        case elevated
        /// At/above the engine's raise threshold.
        case high
    }

    public enum Direction: String, Equatable, Sendable, Codable {
        case rising, steady, falling
    }

    /// The whole-number score shown on screen: clamped to 0–100, rounded half-up.
    public static func displayScore(_ score: Double) -> Int {
        let clamped = min(100.0, max(0.0, score))
        return Int((clamped + 0.5).rounded(.down))
    }

    public static func band(score: Double, baselineTrusted: Bool) -> Band {
        guard baselineTrusted else { return .learning }
        if score >= IllnessSignalEngine.raiseThreshold { return .high }
        if score >= IllnessSignalEngine.mildThreshold { return .elevated }
        return .low
    }

    /// Direction of the newest score against the mean of up to `directionLookback` preceding present
    /// scores. `scores` is oldest → newest; nil marks a day with no evaluation. Returns nil when today has
    /// no score or there is nothing earlier to compare with.
    public static func direction(_ scores: [Double?]) -> Direction? {
        guard let latest = scores.last ?? nil else { return nil }
        let prior = scores.dropLast().compactMap { $0 }.suffix(directionLookback)
        guard !prior.isEmpty else { return nil }
        let reference = prior.reduce(0, +) / Double(prior.count)
        let delta = latest - reference
        if delta >= directionDelta { return .rising }
        if delta <= -directionDelta { return .falling }
        return .steady
    }
}
