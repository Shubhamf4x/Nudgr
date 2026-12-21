package com.nudgr.nudgr

import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

internal data class TimedTask(val title: String, val due: Long) {
    companion object {
        fun from(title: String, time: String, completed: Boolean, zone: ZoneId): TimedTask? {
            if (completed || title.isBlank() || time.isBlank()) return null
            val due = runCatching {
                val parsed = DateTimeFormatter.ISO_DATE_TIME.parse(time)
                val local = LocalDateTime.from(parsed).withSecond(0).withNano(0)
                val offset = parsed.query(java.time.temporal.TemporalQueries.offset())
                local.atZone(offset ?: zone).toInstant().toEpochMilli()
            }.getOrNull() ?: return null
            return TimedTask(title, due)
        }
    }
}

internal data class TaskWindow(val visible: List<TimedTask>, val next: Long?) {
    companion object {
        fun at(tasks: Sequence<TimedTask>, now: Long): TaskWindow {
            val first = mutableListOf<TimedTask>()
            for (task in tasks) {
                if (task.due + 60_000L <= now) continue
                if (first.isEmpty() || task.due < first.first().due) first.clear()
                if (first.isEmpty() || task.due == first.first().due) first.add(task)
            }
            val due = first.firstOrNull()?.due ?: return TaskWindow(emptyList(), null)
            val start = due - 300_000L
            return if (now < start) TaskWindow(emptyList(), start)
                else TaskWindow(first, due + 60_000L)
        }
    }
}
