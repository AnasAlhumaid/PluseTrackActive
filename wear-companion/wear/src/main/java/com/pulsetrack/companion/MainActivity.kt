package com.pulsetrack.companion

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import android.net.Uri
import android.text.InputFilter
import android.text.InputType
import android.view.Gravity
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.health.services.client.HealthServices
import androidx.health.services.client.MeasureCallback
import androidx.health.services.client.data.Availability
import androidx.health.services.client.data.DataPointContainer
import androidx.health.services.client.data.DataType
import androidx.health.services.client.data.DeltaDataType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.guava.await
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.time.Instant

class MainActivity : Activity() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private lateinit var content: LinearLayout
    private lateinit var status: TextView
    private lateinit var monitoringStatus: TextView
    private lateinit var stepsStatus: TextView
    private var measureCallback: MeasureCallback? = null
    private var measureGeneration = 0
    private var busy = false
    private var requestedAction = ""
    private var resumeBackgroundAfterSettings = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        render()
    }

    override fun onResume() {
        super.onResume()
        if (LocalPhoneLink.enabled(this) || (CompanionStorage.session(this) != null && !CompanionStorage.isRevoked(this))) {
            SyncWorker.schedule(this)
        }
        if (::status.isInitialized && LocalPhoneLink.enabled(this)) {
            status.setText(if (LocalPhoneLink.bound(this)) R.string.local_bound else R.string.local_waiting)
        }
        updateMonitoringStatus()
        if (resumeBackgroundAfterSettings) {
            resumeBackgroundAfterSettings = false
            if (HeartMonitoring.hasBackgroundPermission(this)) enableBackground()
            else Toast.makeText(this, R.string.background_permission, Toast.LENGTH_LONG).show()
        }
    }

    private fun text(resource: Int, size: Float = 14f): TextView = TextView(this).apply {
        setText(resource); textSize = size; setTextColor(Color.WHITE)
        gravity = Gravity.CENTER; setPadding(0, 8, 0, 8)
    }

    private fun button(resource: Int, action: () -> Unit) {
        content.addView(Button(this).apply { setText(resource); isAllCaps = false; setOnClickListener { if (!busy) action() } })
    }

    private fun render() {
        content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL
            setPadding(28, 35, 28, 40)
        }
        setContentView(ScrollView(this).apply { addView(content) })
        content.addView(text(R.string.app_name, 19f))
        content.addView(text(R.string.pilot))
        monitoringStatus = text(R.string.automatic_off)
        content.addView(monitoringStatus)
        stepsStatus = text(R.string.steps_off)
        stepsStatus.visibility = if (LocalPhoneLink.enabled(this)) android.view.View.VISIBLE else android.view.View.GONE
        content.addView(stepsStatus)
        updateMonitoringStatus()
        status = text(R.string.sync_hint)
        if (LocalPhoneLink.enabled(this)) {
            content.addView(text(R.string.local_intro))
            status.setText(if (LocalPhoneLink.bound(this)) R.string.local_bound else R.string.local_waiting)
            button(R.string.local_check) { render() }
            button(R.string.background) { ensureSensorPermission("background") }
            button(R.string.measure) { ensureSensorPermission("measure") }
            content.addView(text(R.string.steps_notice, 12f))
            button(R.string.steps_enable) {
                if (!LocalPhoneLink.bound(this)) status.setText(R.string.local_waiting)
                else if (!HeartMonitoring.hasStepsPermission(this)) requestPermissions(arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), 102)
                else enableSteps()
            }
            button(R.string.stop_automatic) {
                scope.launch {
                    runCatching { HeartMonitoring.disable(this@MainActivity) }
                    updateMonitoringStatus(); status.setText(R.string.automatic_stopped)
                }
            }
            button(R.string.settings) { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))) }
            button(R.string.local_disconnect) {
                scope.launch {
                    LocalPhoneLink.clear(this@MainActivity)
                    runCatching { HeartMonitoring.disable(this@MainActivity) }
                    SyncWorker.cancel(this@MainActivity)
                    runCatching { LocalPhoneLink.deleteSnapshot(this@MainActivity) }
                    render()
                }
            }
            content.addView(status)
            return
        }
        if (CompanionStorage.session(this) == null) {
            content.addView(text(R.string.local_intro))
            button(R.string.local_approve) {
                SyncWorker.cancel(this)
                LocalPhoneLink.approve(this)
                SyncWorker.schedule(this)
                render()
            }
        }
        if (BuildConfig.API_BASE_URL.isEmpty()) {
            content.addView(text(R.string.cloud_unavailable)); return
        }
        if (CompanionStorage.session(this) == null) {
            content.addView(text(R.string.intro))
            val code = EditText(this).apply {
                hint = getString(R.string.code_hint)
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS
                filters = arrayOf(InputFilter.AllCaps(), InputFilter.LengthFilter(10))
                gravity = Gravity.CENTER
                textDirection = android.view.View.TEXT_DIRECTION_LTR
                setSingleLine()
            }
            content.addView(code)
            content.addView(text(R.string.privacy, 12f))
            button(R.string.pair) { pair(code.text.toString().trim().uppercase()) }
        } else {
            content.addView(text(R.string.paired))
            if (CompanionStorage.isRevoked(this)) status.setText(R.string.expired)
            else {
                button(R.string.background) { ensureSensorPermission("background") }
                button(R.string.measure) { ensureSensorPermission("measure") }
            }
            button(R.string.settings) { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))) }
            button(R.string.forget) {
                scope.launch {
                    runCatching { HeartMonitoring.disable(this@MainActivity) }
                    SyncWorker.cancel(this@MainActivity)
                    CompanionStorage.forget(this@MainActivity)
                    render()
                }
            }
            content.addView(text(R.string.forget_note, 12f))
        }
        content.addView(status)
    }

    private fun pair(code: String) {
        if (!Regex("^[A-HJ-NP-Z2-9]{10}$").matches(code)) { status.setText(R.string.failed); return }
        busy = true
        scope.launch {
            try {
                val reply = withContext(Dispatchers.IO) {
                    CompanionApi.request("/pair", JSONObject().put("code", code).put("device", "${Build.MANUFACTURER} ${Build.MODEL}"))!!
                }
                val session = WatchSession(reply.getString("sessionId"), reply.getString("writeToken"), reply.getString("expiresAt"))
                check(Regex("^[a-f0-9]{32}$").matches(session.sessionId) && session.writeToken.length >= 32)
                CompanionStorage.save(this@MainActivity, session)
                SyncWorker.schedule(this@MainActivity)
                render()
            } catch (_: Exception) { status.setText(R.string.failed) }
            finally { busy = false }
        }
    }

    private fun ensureSensorPermission(action: String) {
        if (LocalPhoneLink.enabled(this) && !LocalPhoneLink.bound(this)) {
            status.setText(R.string.local_waiting); return
        }
        requestedAction = action
        if (checkSelfPermission(Manifest.permission.BODY_SENSORS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.BODY_SENSORS), 100)
        } else if (action == "background") enableBackground() else measure()
    }

    private fun enableBackground() {
        if (!HeartMonitoring.hasBackgroundPermission(this)) {
            // Android requires foreground and background sensors to be requested separately.
            if (Build.VERSION.SDK_INT >= 33) requestPermissions(arrayOf(Manifest.permission.BODY_SENSORS_BACKGROUND), 101)
            return
        }
        busy = true
        status.setText(R.string.background_enabling)
        monitoringStatus.setText(R.string.background_enabling)
        scope.launch {
            try {
                HeartMonitoring.enable(this@MainActivity)
                status.setText(R.string.background_enabled)
                Toast.makeText(this@MainActivity, R.string.automatic_enabled_short, Toast.LENGTH_LONG).show()
            } catch (_: Exception) {
                status.setText(R.string.background_failed)
                Toast.makeText(this@MainActivity, R.string.background_failed, Toast.LENGTH_LONG).show()
            } finally { busy = false; updateMonitoringStatus() }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 102) {
            if (grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }) enableSteps()
            else {
                status.setText(R.string.steps_permission)
                Toast.makeText(this, R.string.steps_permission, Toast.LENGTH_LONG).show()
                updateMonitoringStatus()
            }
            return
        }
        if (grantResults.isEmpty() || grantResults.any { it != PackageManager.PERMISSION_GRANTED }) {
            status.setText(if (requestCode == 101) R.string.background_permission else R.string.permission_denied)
            updateMonitoringStatus()
            if (requestCode == 101) {
                AlertDialog.Builder(this).setMessage(R.string.background_permission)
                    .setPositiveButton(R.string.settings) { _, _ ->
                        resumeBackgroundAfterSettings = true
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    }
                    .setNegativeButton(android.R.string.cancel, null).show()
            }
            return
        }
        if (requestCode == 101 || requestedAction == "background") enableBackground() else measure()
    }

    private fun enableSteps() {
        busy = true
        stepsStatus.setText(R.string.steps_enabling)
        scope.launch {
            try {
                HeartMonitoring.enableSteps(this@MainActivity)
                status.setText(R.string.steps_enabled)
                Toast.makeText(this@MainActivity, R.string.steps_enabled, Toast.LENGTH_LONG).show()
            } catch (_: Exception) {
                status.setText(R.string.steps_failed)
                Toast.makeText(this@MainActivity, R.string.steps_failed, Toast.LENGTH_LONG).show()
            } finally { busy = false; updateMonitoringStatus() }
        }
    }

    private fun updateMonitoringStatus() {
        if (!::monitoringStatus.isInitialized) return
        monitoringStatus.setText(when {
            !HeartMonitoring.hasBackgroundPermission(this) -> R.string.automatic_needs_permission
            CompanionStorage.automatic(this) -> R.string.background_enabled
            else -> R.string.automatic_off
        })
        if (::stepsStatus.isInitialized) stepsStatus.setText(when {
            !HeartMonitoring.hasStepsPermission(this) -> R.string.steps_permission
            CompanionStorage.stepsAutomatic(this) -> R.string.steps_enabled
            else -> R.string.steps_off
        })
    }

    private fun measure() {
        if (measureCallback != null) return
        scope.launch {
            val client = HealthServices.getClient(this@MainActivity).measureClient
            try {
                val capabilities = client.getCapabilitiesAsync().await()
                if (DataType.HEART_RATE_BPM !in capabilities.supportedDataTypesMeasure) { status.setText(R.string.unsupported); return@launch }
                status.setText(R.string.measuring)
                val generation = ++measureGeneration
                val callback = object : MeasureCallback {
                    override fun onAvailabilityChanged(dataType: DeltaDataType<*, *>, availability: Availability) {}
                    override fun onDataReceived(data: DataPointContainer) {
                        val point = data.getData(DataType.HEART_RATE_BPM).lastOrNull { it.value.isFinite() && it.value in 20.0..250.0 } ?: return
                        if (measureCallback !== this) return
                        val boot = Instant.ofEpochMilli(System.currentTimeMillis() - SystemClock.elapsedRealtime())
                        CompanionStorage.enqueue(this@MainActivity, point.value, boot.plus(point.timeDurationFromBoot))
                        SyncWorker.flush(this@MainActivity)
                        status.text = getString(R.string.reading, point.value.toInt())
                        stopMeasurement()
                    }
                }
                measureCallback = callback
                client.registerMeasureCallback(DataType.HEART_RATE_BPM, callback)
                delay(45000)
                if (measureCallback === callback && generation == measureGeneration) {
                    stopMeasurement(); status.setText(R.string.no_reading)
                }
            } catch (_: Exception) { stopMeasurement(); status.setText(R.string.failed) }
        }
    }

    private fun stopMeasurement() {
        measureCallback?.let { HealthServices.getClient(this).measureClient.unregisterMeasureCallbackAsync(DataType.HEART_RATE_BPM, it) }
        measureCallback = null
    }

    override fun onStop() { stopMeasurement(); super.onStop() }
    override fun onDestroy() { scope.cancel(); super.onDestroy() }
}
