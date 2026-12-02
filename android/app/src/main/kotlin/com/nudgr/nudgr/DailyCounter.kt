package com.nudgr.nudgr

internal object DailyCounter {
    fun advance(steps: Int, previous: Int, reading: Int, sameDay: Boolean): Int {
        if (!sameDay) return 0
        if (previous < 0) return steps
        val delta = if (reading >= previous) reading - previous else reading
        return steps + delta
    }
}
