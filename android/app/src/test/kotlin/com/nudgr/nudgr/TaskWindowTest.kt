package com.nudgr.nudgr

import java.time.ZoneId
import java.time.Instant
import org.junit.Assert.*
import org.junit.Test

class TaskWindowTest {
    private val minute = 60_000L
    private val ten = Instant.parse("2026-12-22T04:30:00Z").toEpochMilli()
    private val zone = ZoneId.of("Asia/Kolkata")
    private val first = TimedTask("Call", ten)
    private fun at(offset: Long, vararg tasks: TimedTask) =
        TaskWindow.at(tasks.asSequence(), ten + offset)

    @Test fun showsFiveMinutesEarlyAndExpiresAfterDueMinute() {
        assertEquals(TaskWindow(emptyList(), ten - 5 * minute), at(-5 * minute - 1, first))
        val visible = TaskWindow(listOf(first), ten + minute)
        assertEquals(visible, at(-5 * minute, first))
        assertEquals(visible, at(0, first))
        assertEquals(visible, at(minute - 1, first))
        assertEquals(TaskWindow(emptyList(), null), at(minute, first))
    }

    @Test fun overlapsAdvanceInOrderAndTiesShareOneCard() {
        val next = TimedTask("Read", ten + 3 * minute)
        val tie = TimedTask("Send", ten)
        assertEquals(listOf(first, tie), at(0, next, first, tie).visible)
        assertEquals(listOf(next), at(minute, first, next).visible)
        assertEquals(listOf(next), at(0, next).visible)
        assertTrue(at(0).visible.isEmpty())
    }

    @Test fun delayedDeliverySkipsExpiredTasksAndWaitsForNextWindow() {
        val later = TimedTask("Walk", ten + 60 * minute)
        assertEquals(TaskWindow(emptyList(), ten + 55 * minute), at(15 * minute, later, first))
        assertEquals(listOf(later), at(57 * minute, later, first).visible)
    }

    @Test fun localAndUtcDatesMatchAndInvalidTasksAreIgnored() {
        val local = "2026-12-22T10:00:00.000"
        assertEquals(first, TimedTask.from("Call", local, false, zone))
        assertEquals(first, TimedTask.from("Call", "2026-12-22T04:30:00.000Z", false, zone))
        assertNull(TimedTask.from("Call", local, true, zone))
        assertNull(TimedTask.from("Call", "", false, zone))
        assertNull(TimedTask.from("Call", "invalid", false, zone))
    }
}
