package com.nudgr.nudgr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DailyCounterTest {
    @Test fun ignoreInitialDuplicateAndStaleReadings() {
        assertEquals(0, DailyCounter.delta(-1, 10020))
        assertEquals(0, DailyCounter.delta(10020, 10020))
        assertEquals(0, DailyCounter.delta(10020, 10019))
        assertEquals(4, DailyCounter.delta(10020, 10024))
    }

    @Test fun restartRebootAndPauseUseDifferentBaselines() {
        assertEquals(6, DailyCounter.delta(DailyCounter.baseline(510, true, 1, 1), 516))
        assertEquals(9, DailyCounter.delta(DailyCounter.baseline(510, true, 1, 2), 9))
        assertEquals(0, DailyCounter.delta(DailyCounter.baseline(null, true, 1, 1), 560))
    }

    @Test fun trackingResumesOnlyForSignedInAccountsAlreadyUsingIt() {
        assertTrue(DailyCounter.shouldResume("uid", false, false, true, true))
        assertFalse(DailyCounter.shouldResume(null, false, false, true, true))
        assertFalse(DailyCounter.shouldResume("", false, false, true, true))
        assertFalse(DailyCounter.shouldResume("uid", true, false, true, true))
        assertFalse(DailyCounter.shouldResume("uid", false, true, true, true))
        assertFalse(DailyCounter.shouldResume("uid", false, false, false, true))
        assertFalse(DailyCounter.shouldResume("uid", false, false, true, false))
    }

    @Test fun goalAlertsOncePerDay() {
        assertFalse(DailyCounter.goalReached(9999, 10000, "2026-12-25", null))
        assertTrue(DailyCounter.goalReached(10000, 10000, "2026-12-25", "2026-12-24"))
        assertFalse(DailyCounter.goalReached(12000, 10000, "2026-12-25", "2026-12-25"))
        assertFalse(DailyCounter.goalReached(5, 0, "2026-12-25", null))
    }

    @Test fun ongoingTrackingKeepsFirstBatchWhileColdStartExcludesPreviousDay() {
        assertEquals(7, DailyCounter.delta(1000, 1007))
        assertEquals(0, DailyCounter.delta(DailyCounter.baseline(1000, false, 1, 1), 1007))
    }
}
