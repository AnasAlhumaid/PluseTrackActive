package com.pulsetrack.phone

import com.pulsetrack.link.LinkProtocol
import com.pulsetrack.link.WatchBrand
import org.junit.Assert.*
import org.junit.Test

class LinkProtocolTest {
    private val session = "01234567-89ab-cdef-0123-456789abcdef"
    private val now = 1_800_000_000_000L

    @Test fun onlyExpectedWatchAndSessionAreAccepted() {
        assertTrue(LinkProtocol.accepts("watch7", session, "watch7", session))
        assertFalse(LinkProtocol.accepts("watch7", session, "other-watch", session))
        assertFalse(LinkProtocol.accepts("watch7", session, "watch7", "11234567-89ab-cdef-0123-456789abcdef"))
    }
    @Test fun disconnectRejectsLateCachedPackets() {
        assertFalse(LinkProtocol.accepts(null, null, "watch7", session))
        assertFalse(LinkProtocol.accepts("watch7", null, "watch7", session))
    }
    @Test fun rejectsMalformedSessions() {
        assertFalse(LinkProtocol.validSession("-".repeat(36)))
        assertFalse(LinkProtocol.validSession("../../private"))
        assertFalse(LinkProtocol.validSession(""))
    }
    @Test fun checksRealisticFiniteHeartRates() {
        assertTrue(LinkProtocol.validHeartRate(72.0, now, now))
        listOf(Double.NaN, Double.POSITIVE_INFINITY, 0.0, 19.0, 251.0).forEach {
            assertFalse(LinkProtocol.validHeartRate(it, now, now))
        }
    }
    @Test fun rejectsStaleFutureAndMissingTimestamps() {
        assertFalse(LinkProtocol.validHeartRate(72.0, now - LinkProtocol.MAX_AGE_MS - 1, now))
        assertFalse(LinkProtocol.validHeartRate(72.0, now + 300_001, now))
        assertFalse(LinkProtocol.validHeartRate(72.0, 0, now))
    }
    @Test fun retriesAndOutOfOrderDeliveryNeverReplaceNewerReadings() {
        assertTrue(LinkProtocol.shouldReplace(null, now))
        assertFalse(LinkProtocol.shouldReplace(now, now))
        assertFalse(LinkProtocol.shouldReplace(now, now - 1))
        assertTrue(LinkProtocol.shouldReplace(now, now + 1))
    }
    @Test fun brandsNeverMixPhoneOrOtherVendorOrigins() {
        WatchBrand.entries.forEach { brand ->
            assertTrue(brand.acceptsOrigin(brand.origin))
            assertFalse(brand.acceptsOrigin("com.pulsetrack.companion"))
            WatchBrand.entries.filter { it != brand }.forEach { other -> assertFalse(brand.acceptsOrigin(other.origin)) }
        }
    }
    @Test fun amazfitDoesNotAdvertiseAWearOsConnection() {
        assertFalse(WatchBrand.AMAZFIT.supportsWearLink)
        assertTrue(WatchBrand.SAMSUNG.supportsWearLink)
        assertTrue(WatchBrand.XIAOMI.supportsWearLink)
    }
}
