package com.pulsetrack.phone

import android.content.Context
import android.net.Uri
import android.os.Build
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.google.android.gms.wearable.DataItem
import com.google.android.gms.wearable.DataItemAsset
import com.google.android.gms.wearable.PutDataMapRequest
import com.pulsetrack.link.LinkProtocol
import com.pulsetrack.link.WatchBrand
import org.json.JSONObject
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import java.time.Instant
import java.time.ZoneId

@RunWith(AndroidJUnit4::class)
class PhoneStoreTest {
    private lateinit var context: Context
    @Before fun prepare() {
        Assume.assumeTrue("Storage tests only run on an emulator", Build.HARDWARE.contains("ranchu") || Build.FINGERPRINT.contains("generic"))
        context = InstrumentationRegistry.getInstrumentation().targetContext
        PhoneStore.select(context, WatchBrand.SAMSUNG)
    }
    @After fun cleanup() { if (::context.isInitialized) PhoneStore.clear(context) }

    private fun packet(session: String, node: String = "watch7", bpm: Double = 72.0, time: Long = System.currentTimeMillis(),
        steps: Long? = null, stepsAt: Long = time, stepsStart: Long = Instant.ofEpochMilli(stepsAt)
            .atZone(ZoneId.of("Asia/Riyadh")).toLocalDate().atStartOfDay(ZoneId.of("Asia/Riyadh")).toInstant().toEpochMilli(),
        stepsZone: String = "Asia/Riyadh"): DataItem {
        val request = PutDataMapRequest.create(LinkProtocol.SNAPSHOT).apply {
            dataMap.putInt("version", 1); dataMap.putString("session", session)
            dataMap.putString("device", "Synthetic test Watch7")
            dataMap.putDouble("bpm", bpm); dataMap.putLong("measuredAt", time)
            dataMap.putBoolean("automatic", false)
            dataMap.putString("watchZone", stepsZone)
            dataMap.putBoolean("stepsAutomatic", steps != null)
            if (steps != null) {
                dataMap.putLong("steps", steps); dataMap.putLong("stepsAt", stepsAt)
                dataMap.putLong("stepsStart", stepsStart); dataMap.putString("stepsZone", stepsZone)
            }
        }.asPutDataRequest()
        return object : DataItem {
            private var bytes = request.data
            override fun getUri() = Uri.parse("wear://$node${LinkProtocol.SNAPSHOT}")
            override fun getData(): ByteArray? = bytes
            override fun setData(data: ByteArray?): DataItem { bytes = data; return this }
            override fun getAssets(): MutableMap<String, DataItemAsset> = mutableMapOf()
            override fun freeze(): DataItem = this
            override fun isDataValid() = true
        }
    }
    @Test fun receivesOnlyBoundSessionAndPreservesMeasurementTime() {
        val session = PhoneStore.begin(context, "wear", "watch7")
        PhoneStore.acceptWatch(context, packet(session, node = "other"))
        assertNull(PhoneStore.snapshot(context))
        val time = System.currentTimeMillis() - 3000
        PhoneStore.acceptWatch(context, packet(session, time = time))
        assertEquals(72.0, PhoneStore.snapshot(context)!!.getDouble("heartRate"), 0.01)
        assertEquals(time, PhoneStore.snapshot(context)!!.getLong("heartAt"))
        PhoneStore.acceptWatch(context, packet(session, bpm = 60.0, time = time - 1000))
        assertEquals(72.0, PhoneStore.snapshot(context)!!.getDouble("heartRate"), 0.01)
    }
    @Test fun disconnectedAndReplacedLinksRejectQueuedSamples() {
        val old = PhoneStore.begin(context, "wear", "watch7")
        PhoneStore.clear(context)
        PhoneStore.acceptWatch(context, packet(old))
        assertNull(PhoneStore.snapshot(context))
        PhoneStore.begin(context, "wear", "watch7")
        PhoneStore.acceptWatch(context, packet(old))
        assertNull(PhoneStore.snapshot(context))
    }
    @Test fun healthImportCannotMixVendorsOrLateRequests() {
        val samsung = PhoneStore.begin(context, "health")
        PhoneStore.acceptHealth(context, samsung, WatchBrand.SAMSUNG, JSONObject().put("steps", 1234))
        assertEquals(1234, PhoneStore.snapshot(context)!!.getInt("steps"))
        PhoneStore.select(context, WatchBrand.AMAZFIT)
        PhoneStore.begin(context, "health")
        PhoneStore.acceptHealth(context, samsung, WatchBrand.SAMSUNG, JSONObject().put("steps", 9999))
        assertNull(PhoneStore.snapshot(context))
    }
    @Test fun unavailableMetricsAreRemovedNotReplacedWithZeros() {
        val session = PhoneStore.begin(context, "health")
        PhoneStore.acceptHealth(context, session, WatchBrand.SAMSUNG, JSONObject().put("steps", 1234))
        PhoneStore.acceptHealth(context, session, WatchBrand.SAMSUNG, JSONObject().put("receivedAt", 100))
        assertFalse(PhoneStore.snapshot(context)!!.has("steps"))
    }
    @Test fun dailyTotalsReplaceInsteadOfAddingAndKeepTheirOwnMeasurementTime() {
        val session = PhoneStore.begin(context, "wear", "watch7")
        val at = System.currentTimeMillis() - 3000
        val first = packet(session, steps = 1000, time = at)
        PhoneStore.acceptWatch(context, first)
        PhoneStore.acceptWatch(context, first)
        assertEquals(1000L, PhoneStore.snapshot(context)!!.getLong("steps"))
        PhoneStore.acceptWatch(context, packet(session, steps = 1250, stepsAt = at + 1000, time = at))
        val result = PhoneStore.snapshot(context)!!
        assertEquals(1250L, result.getLong("steps"))
        assertEquals(at + 1000, result.getLong("stepsAt"))
        assertEquals(at, result.getLong("heartAt"))
        assertEquals("Asia/Riyadh", result.getString("stepsZone"))
        assertTrue(result.getBoolean("stepsAutomatic"))
    }
    @Test fun oldStepPacketsCannotOverwriteNewerTotalsButNewerCorrectionsCan() {
        val session = PhoneStore.begin(context, "wear", "watch7")
        val at = System.currentTimeMillis() - 3000
        PhoneStore.acceptWatch(context, packet(session, steps = 1000, time = at))
        PhoneStore.acceptWatch(context, packet(session, steps = 2000, stepsAt = at - 1000, time = at + 1000))
        assertEquals(1000L, PhoneStore.snapshot(context)!!.getLong("steps"))
        assertEquals(at + 1000, PhoneStore.snapshot(context)!!.getLong("heartAt"))
        PhoneStore.acceptWatch(context, packet(session, steps = 950, stepsAt = at + 2000))
        assertEquals(950L, PhoneStore.snapshot(context)!!.getLong("steps"))
    }
    @Test fun stepsArriveWithoutAHeartRateAndLegacyHeartPacketsStillWork() {
        val session = PhoneStore.begin(context, "wear", "watch7")
        PhoneStore.acceptWatch(context, packet(session, steps = 0, bpm = Double.NaN))
        assertEquals(0L, PhoneStore.snapshot(context)!!.getLong("steps"))
        assertFalse(PhoneStore.snapshot(context)!!.has("heartRate"))
        PhoneStore.acceptWatch(context, packet(session))
        assertEquals(72.0, PhoneStore.snapshot(context)!!.getDouble("heartRate"), 0.01)
        assertEquals(0L, PhoneStore.snapshot(context)!!.getLong("steps"))
    }
    @Test fun invalidStepsDoNotBecomeZeroOrDiscardValidHeartRate() {
        val session = PhoneStore.begin(context, "wear", "watch7")
        PhoneStore.acceptWatch(context, packet(session, steps = -1))
        assertFalse(PhoneStore.snapshot(context)!!.has("steps"))
        assertEquals(72.0, PhoneStore.snapshot(context)!!.getDouble("heartRate"), 0.01)
        PhoneStore.acceptWatch(context, packet(session, steps = 123, stepsZone = "invalid/zone"))
        assertFalse(PhoneStore.snapshot(context)!!.has("steps"))
    }
    @Test fun aNewSessionCannotInheritPreviousStepTotals() {
        val old = PhoneStore.begin(context, "wear", "watch7")
        PhoneStore.acceptWatch(context, packet(old, steps = 1234))
        PhoneStore.begin(context, "wear", "watch7")
        PhoneStore.acceptWatch(context, packet(old, steps = 9999))
        assertNull(PhoneStore.snapshot(context))
    }
    @Test fun aGenuineNewDayZeroReplacesThePreviousDayTotal() {
        val session = PhoneStore.begin(context, "wear", "watch7")
        val now = System.currentTimeMillis()
        val yesterday = Instant.ofEpochMilli(now).atZone(ZoneId.of("Asia/Riyadh")).minusDays(1).toInstant().toEpochMilli()
        PhoneStore.acceptWatch(context, packet(session, steps = 8123, time = yesterday))
        assertFalse(PhoneStore.watchSteps(PhoneStore.snapshot(context)!!)!!.isToday(now))
        PhoneStore.acceptWatch(context, packet(session, steps = 0, time = now))
        assertEquals(0L, PhoneStore.snapshot(context)!!.getLong("steps"))
        assertTrue(PhoneStore.watchSteps(PhoneStore.snapshot(context)!!)!!.isToday(now))
    }
}
