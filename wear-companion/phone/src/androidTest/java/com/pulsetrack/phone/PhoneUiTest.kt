package com.pulsetrack.phone

import android.app.LocaleManager
import android.graphics.Bitmap
import android.os.Build
import android.os.LocaleList
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.widget.RadioButton
import android.widget.ScrollView
import android.widget.TextView
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import com.pulsetrack.link.WatchBrand
import org.json.JSONObject
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import java.io.File
import java.time.Instant
import java.time.ZoneId

@RunWith(AndroidJUnit4::class)
@SdkSuppress(minSdkVersion = 33)
class PhoneUiTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private val context get() = instrumentation.targetContext
    private fun descendants(view: View): List<View> = listOf(view) +
        if (view is ViewGroup) (0 until view.childCount).flatMap { descendants(view.getChildAt(it)) } else emptyList()

    @Before fun setup() {
        Assume.assumeTrue(Build.HARDWARE.contains("ranchu") || Build.FINGERPRINT.contains("generic"))
        PhoneStore.select(context, WatchBrand.SAMSUNG)
    }
    @After fun cleanup() {
        PhoneStore.clear(context)
        context.getSystemService(LocaleManager::class.java).applicationLocales = LocaleList.getEmptyLocaleList()
    }
    private fun checkLanguage(language: String) {
        context.getSystemService(LocaleManager::class.java).applicationLocales = LocaleList.forLanguageTags(language)
        instrumentation.waitForIdleSync()
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                assertEquals(language, activity.resources.configuration.locales[0].language)
                val root = activity.window.decorView
                val labels = descendants(root).filterIsInstance<TextView>().map { it.text.toString() }
                assertTrue(labels.contains(activity.getString(R.string.no_data)))
                assertTrue(labels.contains(activity.getString(R.string.find_watch)))
                assertFalse(labels.any { it == "72" || it == "1234" })
            }
            instrumentation.waitForIdleSync()
            instrumentation.uiAutomation.takeScreenshot()?.let { bitmap ->
                File(context.getExternalFilesDir(null), "phone-$language.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
            scenario.onActivity { activity ->
                descendants(activity.window.decorView).filterIsInstance<RadioButton>()
                    .first { it.text == activity.getString(R.string.amazfit) }.performClick()
                val labels = descendants(activity.window.decorView).filterIsInstance<TextView>().map { it.text.toString() }
                assertFalse(labels.contains(activity.getString(R.string.find_watch)))
                assertTrue(labels.contains(activity.getString(R.string.connect_health)))
                assertTrue(labels.contains(activity.getString(R.string.vendor_guide)))
            }
        }
    }
    @Test fun englishShowsHonestBrandRoutesAndNoDemoReadings() = checkLanguage("en")
    @Test fun arabicShowsHonestBrandRoutesAndNoDemoReadings() = checkLanguage("ar")
    @Test fun noTransportStartsWithoutExplicitConsent() {
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                listOf(R.string.find_watch, R.string.connect_health).forEach { title ->
                    descendants(activity.window.decorView).filterIsInstance<android.widget.Button>()
                        .first { it.text == activity.getString(title) }.performClick()
                    assertNull(PhoneStore.route(context))
                    assertTrue(descendants(activity.window.decorView).filterIsInstance<TextView>()
                        .any { it.text == activity.getString(R.string.consent_required) })
                }
            }
        }
    }

    private fun checkScrollDuringUpdates(language: String) {
        context.getSystemService(LocaleManager::class.java).applicationLocales = LocaleList.forLanguageTags(language)
        instrumentation.waitForIdleSync()
        // No node: foreground refresh returns locally, without contacting a real watch.
        PhoneStore.begin(context, "wear")
        val snapshot = JSONObject().put("device", "Synthetic UI test watch")
            .put("heartRate", 72).put("heartAt", System.currentTimeMillis() - 1000)
            .put("receivedAt", System.currentTimeMillis()).put("automatic", true)
            .put("steps", 1000).put("stepsAt", System.currentTimeMillis()).put("stepsZone", "Asia/Riyadh")
            .put("watchZone", "Asia/Riyadh").put("stepsAutomatic", true)
            .put("stepsStart", Instant.now().atZone(ZoneId.of("Asia/Riyadh")).toLocalDate()
                .atStartOfDay(ZoneId.of("Asia/Riyadh")).toInstant().toEpochMilli())
        assertTrue(PhoneStore.prefs(context).edit().putString("snapshot", snapshot.toString()).commit())
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            instrumentation.waitForIdleSync()
            lateinit var originalScroll: ScrollView
            lateinit var originalReading: TextView
            var originalY = 0
            scenario.onActivity { activity ->
                val views = descendants(activity.window.decorView)
                originalScroll = views.filterIsInstance<ScrollView>().single()
                originalReading = views.filterIsInstance<TextView>()
                    .single { it.text.toString() == activity.getString(R.string.heart_rate) + "  72" }
                originalScroll.scrollTo(0, originalScroll.getChildAt(0).height / 2)
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity {
                originalY = originalScroll.scrollY
                assertTrue("Test must scroll away from the top", originalY > 0)
            }
            // Cover a scheduled check with unchanged data, then a new reading.
            SystemClock.sleep(4500)
            scenario.onActivity { activity ->
                assertSame(originalScroll, descendants(activity.window.decorView).filterIsInstance<ScrollView>().single())
                assertEquals(originalY, originalScroll.scrollY)
            }
            snapshot.put("heartRate", 88).put("heartAt", System.currentTimeMillis())
                .put("receivedAt", System.currentTimeMillis())
                .put("steps", 1250).put("stepsAt", System.currentTimeMillis())
            assertTrue(PhoneStore.prefs(context).edit().putString("snapshot", snapshot.toString()).commit())
            SystemClock.sleep(4500)
            instrumentation.waitForIdleSync()
            scenario.onActivity { activity ->
                assertSame(originalScroll, descendants(activity.window.decorView).filterIsInstance<ScrollView>().single())
                assertEquals(originalY, originalScroll.scrollY)
                assertTrue(originalReading.isAttachedToWindow)
                assertEquals(activity.getString(R.string.heart_rate) + "  88", originalReading.text.toString())
                assertTrue(descendants(activity.window.decorView).filterIsInstance<TextView>()
                    .any { it.text.toString() == activity.getString(R.string.steps) + "  1250" })
                descendants(activity.window.decorView).filterIsInstance<android.widget.Button>()
                    .single { it.text == activity.getString(R.string.refresh) }.performClick()
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity { activity ->
                assertSame(originalScroll, descendants(activity.window.decorView).filterIsInstance<ScrollView>().single())
                assertEquals(originalY, originalScroll.scrollY)
                assertTrue(originalReading.isAttachedToWindow)
            }
        }
    }

    @Test fun englishKeepsScrollDuringAutomaticAndManualRefresh() = checkScrollDuringUpdates("en")
    @Test fun arabicKeepsScrollDuringAutomaticAndManualRefresh() = checkScrollDuringUpdates("ar")

    private fun checkYesterdaySteps(language: String) {
        context.getSystemService(LocaleManager::class.java).applicationLocales = LocaleList.forLanguageTags(language)
        instrumentation.waitForIdleSync()
        PhoneStore.begin(context, "wear")
        val zone = ZoneId.of("Asia/Riyadh")
        val yesterday = Instant.now().atZone(zone).toLocalDate().minusDays(1)
        val snapshot = JSONObject().put("device", "Synthetic UI test watch").put("receivedAt", System.currentTimeMillis())
            .put("steps", 8123).put("stepsZone", zone.id).put("watchZone", zone.id).put("stepsAutomatic", true)
            .put("stepsStart", yesterday.atStartOfDay(zone).toInstant().toEpochMilli())
            .put("stepsAt", yesterday.atTime(12, 0).atZone(zone).toInstant().toEpochMilli())
        assertTrue(PhoneStore.prefs(context).edit().putString("snapshot", snapshot.toString()).commit())
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                val labels = descendants(activity.window.decorView).filterIsInstance<TextView>()
                    .filter { it.visibility == View.VISIBLE }.map { it.text.toString() }
                assertTrue(labels.contains(activity.getString(R.string.steps) + "  —"))
                assertFalse(labels.contains(activity.getString(R.string.steps) + "  8123"))
                assertTrue(labels.contains(activity.getString(R.string.watch_steps_waiting)))
                assertTrue(labels.contains(activity.getString(R.string.auto_steps_watch)))
            }
        }
    }

    @Test fun englishDoesNotPresentYesterdayStepsAsToday() = checkYesterdaySteps("en")
    @Test fun arabicDoesNotPresentYesterdayStepsAsToday() = checkYesterdaySteps("ar")
}
