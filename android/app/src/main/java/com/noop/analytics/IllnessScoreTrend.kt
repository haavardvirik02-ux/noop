package com.noop.analytics

// IllnessScoreTrend.kt — presentation helpers for the always-visible illness score card.
// Byte-for-byte mirror of Packages/StrandAnalytics/Sources/StrandAnalytics/IllnessScoreTrend.swift.
//
// Buckets and trends the IllnessSignalEngine's existing 0–100 composite score so the user can see signals
// creeping up before the engine would raise. Never re-scores, never gates the engine's levels or alerts.
//
// WELLNESS ONLY — APPROXIMATE, NOT A DIAGNOSIS. The score is "how far your recovery signals sit from your
// own baseline, in the illness-like direction", not a probability of being ill.
object IllnessScoreTrend {

    /** How many days the trend covers (today included). */
    const val window: Int = 7
    /** A change of at least this many points between today and the recent average reads as a trend. */
    const val directionDelta: Double = 10.0
    /** How many of the preceding days are averaged as the "recent" reference for the direction. */
    const val directionLookback: Int = 3

    /** Coarse, user-facing bucket for a score; thresholds are the engine's own mild/raise thresholds. */
    enum class Band(val raw: String) {
        LEARNING("learning"),
        LOW("low"),
        ELEVATED("elevated"),
        HIGH("high"),
    }

    enum class Direction(val raw: String) {
        RISING("rising"),
        STEADY("steady"),
        FALLING("falling"),
    }

    /** The whole-number score shown on screen: clamped to 0–100, rounded half-up. */
    fun displayScore(score: Double): Int {
        val clamped = score.coerceIn(0.0, 100.0)
        return kotlin.math.floor(clamped + 0.5).toInt()
    }

    fun band(score: Double, baselineTrusted: Boolean): Band {
        if (!baselineTrusted) return Band.LEARNING
        if (score >= IllnessSignalEngine.raiseThreshold) return Band.HIGH
        if (score >= IllnessSignalEngine.mildThreshold) return Band.ELEVATED
        return Band.LOW
    }

    /**
     * Direction of the newest score against the mean of up to [directionLookback] preceding present
     * scores. [scores] is oldest → newest; null marks a day with no evaluation. Returns null when today has
     * no score or there is nothing earlier to compare with.
     */
    fun direction(scores: List<Double?>): Direction? {
        val latest = scores.lastOrNull() ?: return null
        val prior = scores.dropLast(1).filterNotNull().takeLast(directionLookback)
        if (prior.isEmpty()) return null
        val reference = prior.sum() / prior.size
        val delta = latest - reference
        if (delta >= directionDelta) return Direction.RISING
        if (delta <= -directionDelta) return Direction.FALLING
        return Direction.STEADY
    }
}
