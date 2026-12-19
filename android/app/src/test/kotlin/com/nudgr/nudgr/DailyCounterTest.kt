package com.nudgr.nudgr

import org.junit.Assert.assertEquals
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

    @Test fun ongoingTrackingKeepsFirstBatchWhileColdStartExcludesPreviousDay() {
        assertEquals(7, DailyCounter.delta(1000, 1007))
        assertEquals(0, DailyCounter.delta(DailyCounter.baseline(1000, false, 1, 1), 1007))
    }
}
