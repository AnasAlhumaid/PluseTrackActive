package com.pulsetrack.link

import java.time.Instant
import java.time.ZoneId

/** A WHS daily total, never a delta to add to another total. Times describe its actual interval. */
class DailySteps private constructor(
    val count: Long,
    val startAt: Long,
    val measuredAt: Long,
    val zone: String
) {
    val day: String get() = Instant.ofEpochMilli(startAt).atZone(ZoneId.of(zone)).toLocalDate().toString()

    fun isToday(now: Long, currentWatchZone: String = zone): Boolean {
        if (currentWatchZone != zone) return false
        val today = Instant.ofEpochMilli(now).atZone(ZoneId.of(zone)).toLocalDate()
        // A delayed previous-day interval, including one ending exactly at midnight,
        // must not be presented as today's total. Do not invent a zero at midnight.
        return day == today.toString() &&
            Instant.ofEpochMilli(measuredAt).atZone(ZoneId.of(zone)).toLocalDate() == today
    }

    companion object {
        fun create(count: Long, startAt: Long, measuredAt: Long, zone: String, now: Long): DailySteps? {
            if (count !in 0L..1_000_000L || startAt <= 0 || startAt > measuredAt ||
                startAt < now - LinkProtocol.MAX_AGE_MS || measuredAt < now - LinkProtocol.MAX_AGE_MS ||
                measuredAt > now + 300_000 || zone.length !in 1..80) return null
            return runCatching { ZoneId.of(zone); DailySteps(count, startAt, measuredAt, zone) }.getOrNull()
        }
    }
}
