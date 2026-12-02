package com.pulsetrack.phone

import android.os.Build
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assume
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.Assert.assertThrows

/** Opt-in protocol test: target ONLY the temporary phone emulator, never a user's watch. */
@RunWith(AndroidJUnit4::class)
class AdbPairingIntegrationTest {
    @Test fun realTlsPairingConnectsAndRefusesNonWatchHardware() {
        Assume.assumeTrue(Build.HARDWARE.contains("ranchu"))
        val args = InstrumentationRegistry.getArguments()
        val host = args.getString("testAdbHost")
        val pairPort = args.getString("testAdbPairPort")?.toIntOrNull()
        val port = args.getString("testAdbConnectPort")?.toIntOrNull()
        val code = args.getString("testAdbCode")
        Assume.assumeTrue(host in setOf("10.0.2.15", "10.0.2.16") && pairPort != null && port != null && code != null)
        WatchInstaller(InstrumentationRegistry.getInstrumentation().targetContext).use { installer ->
            installer.pair(host!!, pairPort!!, code!!)
            // Genuine ADB pairing and TLS connection, but no APK bytes may be sent to a phone.
            assertThrows(WatchInstaller.NotAWatch::class.java) { installer.inspect(host, port!!) }
        }
    }
}
