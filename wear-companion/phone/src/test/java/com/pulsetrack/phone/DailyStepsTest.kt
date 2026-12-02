package com.pulsetrack.phone

import com.pulsetrack.link.DailySteps
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class DailyStepsTest {
    private val zone = "Asia/Riyadh"
    private fun time(value: String) = Instant.parse(value).toEpochMilli()
    private fun reading(count: Long = 1234, start: Long = time("2026-11-01T21:00:00Z"),
        at: Long = time("2026-11-02T09:00:00Z"), now: Long = at, sourceZone: String = zone) =
        DailySteps.create(count, start, at, sourceZone, now)

    @Test fun keepsWatchTotalAndItsActualInterval() {
        val value = reading()!!
        assertEquals(1234L, value.count)
        assertEquals("2026-11-02", value.day)
        assertEquals(zone, value.zone)
        assertTrue(value.isToday(value.measuredAt))
    }
    @Test fun midnightHidesYesterdayUntilANewObservationArrives() {
        val previous = reading()!!
        val midnight = time("2026-11-02T21:00:00Z")
        assertTrue(previous.isToday(midnight - 1))
        assertFalse(previous.isToday(midnight))
        val reset = reading(count = 0, start = midnight, at = midnight + 1000)!!
        assertEquals("2026-11-03", reset.day)
        assertTrue(reset.isToday(midnight + 1000))
    }
    @Test fun anOldIntervalEndingExactlyAtMidnightIsNotANewDayTotal() {
        val midnight = time("2026-11-02T21:00:00Z")
        assertFalse(reading(at = midnight)!!.isToday(midnight))
        assertTrue(reading(count = 0, start = midnight, at = midnight)!!.isToday(midnight))
    }
    @Test fun delayedBatchesRetainTheirOriginalDay() {
        val delayed = reading(now = time("2026-11-03T09:00:00Z"))!!
        assertEquals("2026-11-02", delayed.day)
        assertFalse(delayed.isToday(time("2026-11-03T09:00:00Z")))
    }
    @Test fun dayUsesTheWatchZoneAndDoesNotRelabelOnTravel() {
        val value = reading(at = time("2026-11-01T22:00:00Z"))!!
        assertTrue(value.isToday(value.measuredAt)) // Still November 1 in UTC, November 2 on watch.
        assertFalse(value.isToday(value.measuredAt, "Europe/London"))
    }
    @Test fun daylightSavingDaysNeedNotBeTwentyFourHours() {
        val sourceZone = "America/New_York"
        listOf("2026-03-08", "2026-11-01").forEach { day ->
            val date = LocalDate.parse(day)
            val start = date.atStartOfDay(ZoneId.of(sourceZone)).toInstant().toEpochMilli()
            val end = date.plusDays(1).atStartOfDay(ZoneId.of(sourceZone)).toInstant().toEpochMilli() - 1
            val value = reading(start = start, at = end, sourceZone = sourceZone)!!
            assertTrue(value.isToday(end))
            assertFalse(value.isToday(end + 1))
        }
    }
    @Test fun rejectsCorruptCountsIntervalsZonesAndClockValues() {
        assertNull(reading(count = -1))
        assertNull(reading(count = Long.MAX_VALUE))
        assertNull(reading(start = 0))
        assertNull(reading(start = time("2026-11-03T09:00:00Z")))
        assertNull(reading(sourceZone = "not/a/timezone"))
        assertNull(reading(sourceZone = "x".repeat(81)))
        assertNull(reading(now = time("2026-11-02T08:54:59Z")))
        assertNull(reading(now = time("2026-11-10T09:00:00Z")))
    }
}
