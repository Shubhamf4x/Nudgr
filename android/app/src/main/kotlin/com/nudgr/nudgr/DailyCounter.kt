package com.nudgr.nudgr

internal object DailyCounter {
    fun baseline(previous: Int?, sameDay: Boolean, savedBoot: Int?, boot: Int): Int = when {
        !sameDay || previous == null || previous < 0 -> -1
        savedBoot != null && savedBoot != boot -> 0
        else -> previous
    }

    fun shouldResume(owner: String?, ended: Boolean, switching: Boolean, tracked: Boolean, allowed: Boolean) =
        !owner.isNullOrEmpty() && !ended && !switching && tracked && allowed

    fun goalReached(steps: Int, goal: Int, today: String, alerted: String?) =
        goal > 0 && steps >= goal && alerted != today

    fun delta(previous: Int, reading: Int): Int =
        if (previous < 0 || reading <= previous) 0 else reading - previous
}
