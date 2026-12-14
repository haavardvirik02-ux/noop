package com.noop.analytics

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Mirror of the Swift IllnessScoreTrendTests — identical inputs and expected outputs (parity guard).
 * Expected values are the stdout of the Swift twin compiled standalone over the same cases.
 */
class IllnessScoreTrendTest {

    @Test fun displayScoreClampsAndRoundsHalfUp() {
        assertEquals(0, IllnessScoreTrend.displayScore(-3.0))
        assertEquals(0, IllnessScoreTrend.displayScore(0.0))
        assertEquals(24, IllnessScoreTrend.displayScore(24.4))
        assertEquals(25, IllnessScoreTrend.displayScore(24.5))
        assertEquals(50, IllnessScoreTrend.displayScore(49.5))
        assertEquals(100, IllnessScoreTrend.displayScore(131.0))
    }

    @Test fun bandFollowsEngineThresholds() {
        assertEquals(IllnessScoreTrend.Band.LOW, IllnessScoreTrend.band(0.0, true))
        assertEquals(IllnessScoreTrend.Band.LOW, IllnessScoreTrend.band(24.9, true))
        assertEquals(IllnessScoreTrend.Band.ELEVATED, IllnessScoreTrend.band(25.0, true))
        assertEquals(IllnessScoreTrend.Band.ELEVATED, IllnessScoreTrend.band(49.9, true))
        assertEquals(IllnessScoreTrend.Band.HIGH, IllnessScoreTrend.band(50.0, true))
        assertEquals(IllnessScoreTrend.Band.LEARNING, IllnessScoreTrend.band(90.0, false))
    }

    @Test fun directionComparesTodayWithRecentAverage() {
        assertEquals(IllnessScoreTrend.Direction.RISING, IllnessScoreTrend.direction(listOf(0.0, 10.0, 12.0, 14.0, 22.0)))
        assertEquals(IllnessScoreTrend.Direction.STEADY, IllnessScoreTrend.direction(listOf(0.0, 10.0, 12.0, 14.0, 21.9)))
        assertEquals(IllnessScoreTrend.Direction.FALLING, IllnessScoreTrend.direction(listOf(0.0, 10.0, 12.0, 14.0, 2.0)))
        assertEquals(IllnessScoreTrend.Direction.STEADY, IllnessScoreTrend.direction(listOf(30.0, 30.0, 30.0)))
    }

    @Test fun directionSkipsMissingDaysAndNeedsAReference() {
        assertEquals(IllnessScoreTrend.Direction.RISING, IllnessScoreTrend.direction(listOf(5.0, null, null, 20.0)))
        assertNull(IllnessScoreTrend.direction(listOf(10.0, 20.0, null)))
        assertNull(IllnessScoreTrend.direction(listOf(null, null, 40.0)))
        assertNull(IllnessScoreTrend.direction(listOf(40.0)))
        assertNull(IllnessScoreTrend.direction(emptyList()))
    }
}
