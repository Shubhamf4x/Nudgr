package com.nudgr.nudgr

internal object DailyCounter {
    fun baseline(previous: Int?, sameDay: Boolean, savedBoot: Int?, boot: Int): Int = when {
        !sameDay || previous == null || previous < 0 -> -1
        savedBoot != null && savedBoot != boot -> 0
        else -> previous
    }

    fun delta(previous: Int, reading: Int): Int =
        if (previous < 0 || reading <= previous) 0 else reading - previous
}
