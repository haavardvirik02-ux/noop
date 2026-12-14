package com.noop.analytics

// AlcoholReadiness.kt — "how ready is my body for a drink tonight?" as a 0–100 score with three bands
// (ready / go easy / skip tonight) and the reasons behind it. Byte-for-byte mirror of
// Packages/StrandAnalytics/Sources/StrandAnalytics/AlcoholReadiness.swift (see it for the rationale).
//
// The inputs are evidence-based; HOW MUCH each lowers the score is a transparent rule of thumb, not a
// validated model. WELLNESS ONLY — never medical advice or a safe-amount claim.
object AlcoholReadiness {

    // ── Tuning constants (pinned by test; mirror the Swift twin exactly) ──
    const val readyThreshold = 70
    const val goEasyFloor = 40
    const val stillRecoveringPenalty = 40
    const val illnessHighPenalty = 60
    const val illnessElevatedPenalty = 35
    const val hrvLowPenalty = 20
    const val hrvVeryLowPenalty = 30
    const val restingHRHighPenalty = 15
    const val restingHRVeryHighPenalty = 25
    const val recentDrinkPenalty = 10
    const val offZ = 1.0
    const val wellOffZ = 2.0
    const val recentDrinkDays = 3

    enum class Level(val raw: String) { READY("ready"), GO_EASY("goEasy"), SKIP("skip") }

    /** Why the score is what it is, in the order the penalties are applied. */
    sealed class Reason {
        object StillRecovering : Reason()
        object IllnessHigh : Reason()
        object IllnessElevated : Reason()
        object HrvLow : Reason()
        object HrvVeryLow : Reason()
        object RestingHRHigh : Reason()
        object RestingHRVeryHigh : Reason()
        data class RecentDrinking(val count: Int) : Reason()
    }

    data class Result(
        /** 0–100, higher = more ready. null while the baseline is still being learned. */
        val score: Int?,
        val level: Level?,
        val reasons: List<Reason>,
        val typicalNightsToRecover: Double?,
    )

    fun level(score: Int): Level = when {
        score >= readyThreshold -> Level.READY
        score >= goEasyFloor -> Level.GO_EASY
        else -> Level.SKIP
    }

    /**
     * [nights] oldest → newest, the newest being this morning's wake-day. [drinkDays] are journal days
     * with alcohol logged. [illnessBand] is today's IllnessScoreTrend band (null = no evaluation).
     */
    fun evaluate(
        nights: List<AlcoholRecovery.Night>,
        drinkDays: Set<String>,
        illnessBand: IllnessScoreTrend.Band?,
    ): Result {
        val recovery = AlcoholRecovery.evaluate(nights, drinkDays)
        val today = nights.lastOrNull()
            ?: return Result(null, null, emptyList(), recovery.typicalNightsToRecover)

        val affected = AlcoholRecovery.excludedNights(drinkDays)
        val byDay = HashMap<String, AlcoholRecovery.Night>()
        for (n in nights) byDay[n.day] = n
        val hrvBase = ArrayList<Double>()
        val rhrBase = ArrayList<Double>()
        for (k in 1..AlcoholRecovery.baselineNights) {
            val day = ActivityCostEngine.shiftDay(today.day, -k) ?: continue
            if (day in affected) continue
            val n = byDay[day] ?: continue
            n.hrv?.let { hrvBase.add(it) }
            n.restingHR?.let { rhrBase.add(it) }
        }
        val hrvStats = if (hrvBase.size >= AlcoholRecovery.minBaselineNights)
            AlcoholRecovery.stats(hrvBase, AlcoholRecovery.hrvSDFloor) else null
        val rhrStats = if (rhrBase.size >= AlcoholRecovery.minBaselineNights)
            AlcoholRecovery.stats(rhrBase, AlcoholRecovery.rhrSDFloor) else null

        // A still-learning illness score does not block this; it contributes nothing until it is ready.
        if (hrvStats == null && rhrStats == null) {
            return Result(null, null, emptyList(), recovery.typicalNightsToRecover)
        }

        var score = 100
        val reasons = ArrayList<Reason>()
        val stillRecovering = recovery.current != null
        if (stillRecovering) { score -= stillRecoveringPenalty; reasons.add(Reason.StillRecovering) }
        when (illnessBand) {
            IllnessScoreTrend.Band.HIGH -> { score -= illnessHighPenalty; reasons.add(Reason.IllnessHigh) }
            IllnessScoreTrend.Band.ELEVATED -> { score -= illnessElevatedPenalty; reasons.add(Reason.IllnessElevated) }
            else -> {}
        }
        // "Still recovering" already IS this morning's vitals being off after drinking — not counted twice.
        if (!stillRecovering && hrvStats != null && today.hrv != null) {
            val z = (today.hrv - hrvStats.mean) / hrvStats.sd
            if (z <= -wellOffZ) { score -= hrvVeryLowPenalty; reasons.add(Reason.HrvVeryLow) }
            else if (z <= -offZ) { score -= hrvLowPenalty; reasons.add(Reason.HrvLow) }
        }
        if (!stillRecovering && rhrStats != null && today.restingHR != null) {
            val z = (today.restingHR - rhrStats.mean) / rhrStats.sd
            if (z >= wellOffZ) { score -= restingHRVeryHighPenalty; reasons.add(Reason.RestingHRVeryHigh) }
            else if (z >= offZ) { score -= restingHRHighPenalty; reasons.add(Reason.RestingHRHigh) }
        }
        var recent = 0
        for (k in 1..recentDrinkDays) {
            val day = ActivityCostEngine.shiftDay(today.day, -k)
            if (day != null && day in drinkDays) recent += 1
        }
        if (recent > 0) { score -= recentDrinkPenalty * recent; reasons.add(Reason.RecentDrinking(recent)) }

        val clamped = score.coerceIn(0, 100)
        return Result(clamped, level(clamped), reasons, recovery.typicalNightsToRecover)
    }
}
