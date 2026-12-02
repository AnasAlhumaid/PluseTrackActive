package com.pulsetrack.phone

import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Build
import android.os.LocaleList
import android.app.LocaleManager
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.Button
import android.widget.CheckBox
import android.widget.EditText
import android.widget.TextView
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Assume
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.security.MessageDigest

@RunWith(AndroidJUnit4::class)
class WatchInstallUiTest {
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private fun views(view: View): List<View> = listOf(view) + if (view is ViewGroup)
        (0 until view.childCount).flatMap { views(view.getChildAt(it)) } else emptyList()
    private fun emulatorOnly() = Assume.assumeTrue(Build.HARDWARE.contains("ranchu") || Build.FINGERPRINT.contains("generic"))

    @Test fun noPairingWithoutSeparateDeveloperConsent() {
        emulatorOnly()
        ActivityScenario.launch(WatchInstallActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                views(activity.window.decorView).filterIsInstance<Button>()
                    .first { it.text == activity.getString(R.string.install_pair) }.performClick()
                assertTrue(views(activity.window.decorView).filterIsInstance<TextView>()
                    .any { it.text == activity.getString(R.string.install_consent_required) })
                assertFalse(views(activity.window.decorView).filterIsInstance<Button>()
                    .any { it.text == activity.getString(R.string.install_confirm) })
            }
        }
    }
    @Test fun screenIsPrivateAndPairingFieldsAreNotSaved() {
        emulatorOnly()
        @Suppress("DEPRECATION")
        val info = context.packageManager.getActivityInfo(ComponentName(context, WatchInstallActivity::class.java), 0)
        assertFalse(info.exported)
        ActivityScenario.launch(WatchInstallActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                assertTrue(activity.window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0)
                assertTrue(views(activity.window.decorView).filterIsInstance<EditText>().all { !it.isSaveEnabled })
            }
        }
    }
    @Test fun invalidInputsNeverAdvanceToConnectionOrInstall() {
        emulatorOnly()
        ActivityScenario.launch(WatchInstallActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                val all = views(activity.window.decorView)
                all.filterIsInstance<CheckBox>().first().isChecked = true
                all.filterIsInstance<EditText>().first().setText("8.8.8.8")
                all.filterIsInstance<Button>().first { it.text == activity.getString(R.string.install_pair) }.performClick()
                assertTrue(views(activity.window.decorView).filterIsInstance<TextView>()
                    .any { it.text == activity.getString(R.string.install_invalid_pair) })
            }
        }
    }
    @Test fun embeddedArchiveIsSignedWatchApkWithMatchingApplicationIdentity() {
        emulatorOnly()
        val file = File(context.cacheDir, "test-bundled-watch.apk")
        try {
            context.assets.open("pulsetrack-watch.apk").use { input -> file.outputStream().use { input.copyTo(it) } }
            @Suppress("DEPRECATION")
            val archive = context.packageManager.getPackageArchiveInfo(file.path,
                PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_CONFIGURATIONS or PackageManager.GET_PERMISSIONS)!!
            @Suppress("DEPRECATION")
            val phone = context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
            assertEquals(context.packageName, archive.packageName)
            assertTrue(archive.reqFeatures?.any { it.name == "android.hardware.type.watch" } == true)
            assertEquals(4L, archive.longVersionCode)
            assertTrue(archive.requestedPermissions?.contains(android.Manifest.permission.ACTIVITY_RECOGNITION) == true)
            val hash = MessageDigest.getInstance("SHA-256")
            assertArrayEquals(hash.digest(phone.signingInfo!!.apkContentsSigners[0].toByteArray()),
                hash.digest(archive.signingInfo!!.apkContentsSigners[0].toByteArray()))
        } finally { file.delete() }
    }
    @Test fun pairingCodeAndConsentDoNotSurviveRecreation() {
        emulatorOnly()
        ActivityScenario.launch(WatchInstallActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                views(activity.window.decorView).filterIsInstance<EditText>().last().setText("123456")
                views(activity.window.decorView).filterIsInstance<CheckBox>().first().isChecked = true
            }
            scenario.recreate()
            scenario.onActivity { activity ->
                assertTrue(views(activity.window.decorView).filterIsInstance<EditText>().all { it.text.isEmpty() })
                assertFalse(views(activity.window.decorView).filterIsInstance<CheckBox>().first().isChecked)
            }
        }
    }
    @Test fun arabicInstallerUsesRtlAndSeparateSafetyConsent() {
        emulatorOnly()
        Assume.assumeTrue(Build.VERSION.SDK_INT >= 33)
        val locales = context.getSystemService(LocaleManager::class.java)
        locales.applicationLocales = LocaleList.forLanguageTags("ar")
        InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        try {
            ActivityScenario.launch(WatchInstallActivity::class.java).use { scenario ->
                scenario.onActivity { activity ->
                    assertEquals("ar", activity.resources.configuration.locales[0].language)
                    assertEquals(View.LAYOUT_DIRECTION_RTL, activity.window.decorView.layoutDirection)
                    assertTrue(views(activity.window.decorView).filterIsInstance<CheckBox>()
                        .any { it.text == activity.getString(R.string.install_consent) && !it.isChecked })
                }
            }
        } finally { locales.applicationLocales = LocaleList.getEmptyLocaleList() }
    }
}
