package com.noop.analytics

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Mirror of the Swift AlcoholReadinessTests — identical fixtures and expected outputs (parity guard). */
class AlcoholReadinessTest {

    /** Day key for night [i] (1-based) of a run starting 2026-01-01. */
    private fun day(i: Int): String = ActivityCostEngine.shiftDay("2026-01-01", i - 1)!!

    private fun nights(
        count: Int,
        hrv: (Int) -> Double? = { 60.0 },
        rhr: (Int) -> Double? = { 56.0 },
    ): List<AlcoholRecovery.Night> = (1..count).map { AlcoholRecovery.Night(day(it), hrv(it), rhr(it)) }

    @Test fun alcoholQuestionMatchesAlcoholOnly() {
        assertTrue(AlcoholRecovery.isAlcoholQuestion("Any alcohol?"))
        assertTrue(AlcoholRecovery.isAlcoholQuestion("Did you have any ALCOHOLIC drinks?"))
        assertFalse(AlcoholRecovery.isAlcoholQuestion("Drink enough water?"))
        assertFalse(AlcoholRecovery.isAlcoholQuestion("Caffeine"))
    }

    @Test fun recoveryEpisodesAndPersonalSummary() {
        val ns = nights(60, hrv = { i ->
            when (i) { 21, 36, 37 -> 50.0; 51 -> 59.0; else -> 60.0 }
        }, rhr = { i ->
            when (i) { 21, 36, 37 -> 62.0; 51 -> 56.5; else -> 56.0 }
        })
        val r = AlcoholRecovery.evaluate(ns, setOf(day(20), day(35), day(50)))
        assertEquals(listOf(day(50), day(35), day(20)), r.episodes.map { it.drinkDay })
        assertEquals(listOf(0, 2, 1), r.episodes.map { it.nightsToRecover })
        assertEquals(List(3) { AlcoholRecovery.Outcome.RECOVERED }, r.episodes.map { it.outcome })
        assertEquals(1.0, r.typicalNightsToRecover!!, 0.0)
        assertEquals(-11.666666666666666, r.averageHRVChangePct!!, 1e-9)
        assertEquals(4.166666666666667, r.averageRestingHRChange!!, 1e-9)
        assertNull(r.current)
    }

    @Test fun interruptedNotWithinWindowAndInsufficient() {
        val ns = nights(50, hrv = { i -> if (i in 21..22 || i in 41..45) 48.0 else 60.0 })
        val r = AlcoholRecovery.evaluate(ns, setOf(day(3), day(20), day(21), day(40)))
        val byDay = r.episodes.associateBy { it.drinkDay }
        assertEquals(AlcoholRecovery.Outcome.INTERRUPTED, byDay[day(20)]?.outcome)
        assertEquals(AlcoholRecovery.Outcome.RECOVERED, byDay[day(21)]?.outcome)
        assertEquals(1, byDay[day(21)]?.nightsToRecover)
        assertEquals(AlcoholRecovery.Outcome.NOT_WITHIN_WINDOW, byDay[day(40)]?.outcome)
        assertNull("insufficient-data episodes are not reported", byDay[day(3)])
        assertNull("needs three recovered episodes", r.typicalNightsToRecover)
    }

    @Test fun steadyMorningIsReady() {
        val r = AlcoholReadiness.evaluate(nights(30), emptySet(), IllnessScoreTrend.Band.LOW)
        assertEquals(100, r.score)
        assertEquals(AlcoholReadiness.Level.READY, r.level)
        assertEquals(emptyList<AlcoholReadiness.Reason>(), r.reasons)
    }

    @Test fun morningAfterDrinkingIsStillRecovering() {
        val ns = nights(30, hrv = { if (it == 30) 50.0 else 60.0 }, rhr = { if (it == 30) 62.0 else 56.0 })
        val r = AlcoholReadiness.evaluate(ns, setOf(day(29)), IllnessScoreTrend.Band.LOW)
        assertEquals(50, r.score)
        assertEquals(AlcoholReadiness.Level.GO_EASY, r.level)
        assertEquals(
            listOf(AlcoholReadiness.Reason.StillRecovering, AlcoholReadiness.Reason.RecentDrinking(1)),
            r.reasons,
        )
    }

    @Test fun illnessAndOffVitalsSaySkip() {
        val ns = nights(30, hrv = { if (it == 30) 55.0 else 60.0 }, rhr = { if (it == 30) 59.0 else 56.0 })
        val r = AlcoholReadiness.evaluate(ns, emptySet(), IllnessScoreTrend.Band.ELEVATED)
        assertEquals(10, r.score)
        assertEquals(AlcoholReadiness.Level.SKIP, r.level)
        assertEquals(
            listOf(
                AlcoholReadiness.Reason.IllnessElevated,
                AlcoholReadiness.Reason.HrvVeryLow,
                AlcoholReadiness.Reason.RestingHRVeryHigh,
            ),
            r.reasons,
        )
    }

    @Test fun slightlyLowHrvStillReady() {
        val ns = nights(30, hrv = { if (it == 30) 57.5 else 60.0 })
        val r = AlcoholReadiness.evaluate(ns, emptySet(), IllnessScoreTrend.Band.LOW)
        assertEquals(80, r.score)
        assertEquals(AlcoholReadiness.Level.READY, r.level)
        assertEquals(listOf<AlcoholReadiness.Reason>(AlcoholReadiness.Reason.HrvLow), r.reasons)
    }

    /** Regression: a regular drinker's baseline must not be starved into a permanent "learning". */
    @Test fun frequentDrinkerStillGetsAScore() {
        val drinks = (3..27 step 3).map { day(it) }.toSet()
        val r = AlcoholReadiness.evaluate(nights(30), drinks, IllnessScoreTrend.Band.LOW)
        assertEquals(90, r.score)
        assertEquals(AlcoholReadiness.Level.READY, r.level)
        assertEquals(listOf<AlcoholReadiness.Reason>(AlcoholReadiness.Reason.RecentDrinking(1)), r.reasons)
    }

    @Test fun learningHasNoScore() {
        assertNull(AlcoholReadiness.evaluate(nights(5), emptySet(), IllnessScoreTrend.Band.LOW).score)
        assertNull(AlcoholReadiness.evaluate(emptyList(), emptySet(), null).score)
    }

    /** A still-learning illness score must not hold drink readiness back; it just adds no penalty. */
    @Test fun learningIllnessScoreDoesNotBlockReadiness() {
        val r = AlcoholReadiness.evaluate(nights(10), emptySet(), IllnessScoreTrend.Band.LEARNING)
        assertEquals(100, r.score)
        assertEquals(AlcoholReadiness.Level.READY, r.level)
        assertEquals(emptyList<AlcoholReadiness.Reason>(), r.reasons)
    }

    @Test fun bandBoundaries() {
        assertEquals(AlcoholReadiness.Level.READY, AlcoholReadiness.level(70))
        assertEquals(AlcoholReadiness.Level.GO_EASY, AlcoholReadiness.level(69))
        assertEquals(AlcoholReadiness.Level.GO_EASY, AlcoholReadiness.level(40))
        assertEquals(AlcoholReadiness.Level.SKIP, AlcoholReadiness.level(39))
    }
}
