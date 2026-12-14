package com.noop.analytics

import kotlin.math.max
import kotlin.math.sqrt

// AlcoholRecovery.kt — how hard did a logged drinking night hit, and how many nights did it take to get
// back to normal? Byte-for-byte mirror of
// Packages/StrandAnalytics/Sources/StrandAnalytics/AlcoholRecovery.swift (see it for the full rationale).
//
// Evidence: alcohol acutely raises nocturnal heart rate and lowers HRV, dose-dependently (Pietilä et al.
// 2018, JMIR Mental Health 5(1):e23). No published model gives a population recovery time, so this engine
// MEASURES each user's own recovery against their own baseline. A drink logged on day D affects the night
// that ends on wake-day D+1 (the L=1 pairing EffectRanker / DoseResponseEngine use).
//
// WELLNESS ONLY — an observation about the user's own numbers, not medical advice.
object AlcoholRecovery {

    // ── Tuning constants (pinned by test; mirror the Swift twin exactly) ──
    const val maxFollowNights = 4
    const val baselineNights = 28
    /** Nights after any drinking day kept out of every baseline (see the Swift twin for why two). */
    const val baselineExcludeNights = 2
    const val minBaselineNights = 7
    const val normalBandSD = 1.0
    const val hrvSDFloor = 2.0
    const val rhrSDFloor = 1.0
    const val minEpisodesForSummary = 3

    /** One night's numbers. [day] is the wake-day key "yyyy-MM-dd". */
    data class Night(val day: String, val hrv: Double?, val restingHR: Double?)

    enum class Outcome(val raw: String) {
        RECOVERED("recovered"),
        STILL_RECOVERING("stillRecovering"),
        NOT_WITHIN_WINDOW("notWithinWindow"),
        INTERRUPTED("interrupted"),
        INSUFFICIENT_DATA("insufficientData"),
    }

    data class Episode(
        val drinkDay: String,
        val impactDay: String,
        val hrvChangePct: Double?,
        val restingHRChange: Double?,
        val nightsToRecover: Int?,
        val outcome: Outcome,
    )

    data class Result(
        /** Every judged episode, newest first. */
        val episodes: List<Episode>,
        val typicalNightsToRecover: Double?,
        val averageHRVChangePct: Double?,
        val averageRestingHRChange: Double?,
        /** The newest episode when it is still in progress, else null. */
        val current: Episode?,
    )

    /** True when a journal question is about alcohol ("alcohol" only — "drink" also catches water). */
    fun isAlcoholQuestion(question: String): Boolean = question.lowercase().contains("alcohol")

    internal data class Stats(val mean: Double, val sd: Double)

    /** [nights] oldest → newest (gaps allowed); [drinkDays] the journal days alcohol was logged "yes". */
    fun evaluate(nights: List<Night>, drinkDays: Set<String>): Result {
        val byDay = HashMap<String, Night>()
        for (n in nights) byDay[n.day] = n
        val lastDay = nights.lastOrNull()?.day

        val affected = excludedNights(drinkDays)

        val episodes = ArrayList<Episode>()
        for (drinkDay in drinkDays.sorted()) {
            val impactDay = ActivityCostEngine.shiftDay(drinkDay, 1) ?: continue
            if (lastDay != null && impactDay > lastDay) continue

            val hrvBase = ArrayList<Double>()
            val rhrBase = ArrayList<Double>()
            for (k in 0 until baselineNights) {
                val day = ActivityCostEngine.shiftDay(drinkDay, -k) ?: continue
                if (day in affected) continue
                val n = byDay[day] ?: continue
                n.hrv?.let { hrvBase.add(it) }
                n.restingHR?.let { rhrBase.add(it) }
            }
            val hrvStats = if (hrvBase.size >= minBaselineNights) stats(hrvBase, hrvSDFloor) else null
            val rhrStats = if (rhrBase.size >= minBaselineNights) stats(rhrBase, rhrSDFloor) else null

            val impact = byDay[impactDay]
            val hrvChange: Double? = run {
                val s = hrvStats ?: return@run null
                val v = impact?.hrv ?: return@run null
                if (s.mean > 0) (v - s.mean) / s.mean * 100.0 else null
            }
            val rhrChange: Double? = run {
                val s = rhrStats ?: return@run null
                val v = impact?.restingHR ?: return@run null
                v - s.mean
            }
            if (hrvChange == null && rhrChange == null) {
                episodes.add(Episode(drinkDay, impactDay, null, null, null, Outcome.INSUFFICIENT_DATA))
                continue
            }

            var outcome = Outcome.NOT_WITHIN_WINDOW
            var nightsToRecover: Int? = null
            for (k in 1..maxFollowNights) {
                val day = ActivityCostEngine.shiftDay(drinkDay, k) ?: break
                if (lastDay != null && day > lastDay) { outcome = Outcome.STILL_RECOVERING; break }
                if (k > 1) {
                    val prev = ActivityCostEngine.shiftDay(drinkDay, k - 1)
                    if (prev != null && prev in drinkDays) { outcome = Outcome.INTERRUPTED; break }
                }
                val n = byDay[day] ?: continue
                if (isNormal(n, hrvStats, rhrStats)) {
                    outcome = Outcome.RECOVERED
                    nightsToRecover = k - 1
                    break
                }
            }
            episodes.add(Episode(drinkDay, impactDay, hrvChange, rhrChange, nightsToRecover, outcome))
        }

        val judged = episodes.filter { it.outcome != Outcome.INSUFFICIENT_DATA }
        val recoveredNights = judged.mapNotNull { if (it.outcome == Outcome.RECOVERED) it.nightsToRecover else null }
        val hrvChanges = judged.mapNotNull { it.hrvChangePct }
        val rhrChanges = judged.mapNotNull { it.restingHRChange }
        val newestFirst = judged.reversed()
        return Result(
            episodes = newestFirst,
            typicalNightsToRecover = if (recoveredNights.size >= minEpisodesForSummary) median(recoveredNights) else null,
            averageHRVChangePct = if (hrvChanges.size >= minEpisodesForSummary) mean(hrvChanges) else null,
            averageRestingHRChange = if (rhrChanges.size >= minEpisodesForSummary) mean(rhrChanges) else null,
            current = newestFirst.firstOrNull()?.takeIf { it.outcome == Outcome.STILL_RECOVERING },
        )
    }

    /** The nights kept out of every baseline: the [baselineExcludeNights] after each drinking day. */
    internal fun excludedNights(drinkDays: Set<String>): Set<String> {
        val out = HashSet<String>()
        for (d in drinkDays) {
            for (k in 1..baselineExcludeNights) ActivityCostEngine.shiftDay(d, k)?.let { out.add(it) }
        }
        return out
    }

    internal fun stats(xs: List<Double>, floor: Double): Stats {
        val m = mean(xs)
        var sumSq = 0.0
        for (x in xs) sumSq += (x - m) * (x - m)
        val sd = if (xs.size > 1) sqrt(sumSq / (xs.size - 1)) else 0.0
        return Stats(m, max(sd, floor))
    }

    internal fun isNormal(n: Night, hrv: Stats?, rhr: Stats?): Boolean {
        var checked = false
        if (hrv != null && n.hrv != null) {
            checked = true
            if (n.hrv < hrv.mean - normalBandSD * hrv.sd) return false
        }
        if (rhr != null && n.restingHR != null) {
            checked = true
            if (n.restingHR > rhr.mean + normalBandSD * rhr.sd) return false
        }
        return checked
    }

    internal fun mean(xs: List<Double>): Double {
        var sum = 0.0
        for (x in xs) sum += x
        return sum / xs.size
    }

    internal fun median(xs: List<Int>): Double {
        val s = xs.sorted()
        val mid = s.size / 2
        return if (s.size % 2 == 1) s[mid].toDouble() else (s[mid - 1] + s[mid]) / 2.0
    }
}
