package com.pulsetrack.phone

import android.app.AlertDialog
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.widget.*
import androidx.activity.ComponentActivity
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import com.google.android.gms.wearable.Wearable
import com.pulsetrack.link.WatchBrand
import kotlinx.coroutines.*
import kotlinx.coroutines.tasks.await
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

class MainActivity : ComponentActivity() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var ticker: Job? = null
    private var busy = false
    private lateinit var content: LinearLayout
    private lateinit var status: TextView
    private var renderedRoute: String? = null
    private var renderedBrand: WatchBrand? = null
    private var renderedSnapshot: String? = null
    private var renderedStepsCurrent = false
    private lateinit var noData: TextView
    private lateinit var noExportedData: TextView
    private lateinit var device: TextView
    private lateinit var origin: TextView
    private lateinit var lastChecked: TextView
    private lateinit var automatic: TextView
    private lateinit var stepsAutomatic: TextView
    private data class ReadingRow(val key: String, val title: Int, val timeKey: String?, val value: TextView, val detail: TextView)
    private val readingRows = mutableListOf<ReadingRow>()
    private val health by lazy { HealthImport(this) }
    private val permissionRequest = registerForActivityResult(PermissionController.createRequestPermissionResultContract()) {
        refresh()
    }
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val scroll = ScrollView(this).apply {
            setBackgroundColor(Color.rgb(5, 15, 25)); isFillViewport = true
        }
        content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; setPadding(dp(22), dp(18), dp(22), dp(28))
        }
        scroll.addView(content)
        scroll.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
            view.setPadding(0, bars.top, 0, bars.bottom); insets
        }
        setContentView(scroll)
        render()
    }
    override fun onResume() {
        super.onResume()
        refresh()
        ticker?.cancel()
        ticker = scope.launch {
            while (isActive) {
                delay(4000)
                // Observe persisted listener updates without repeatedly sending radio messages.
                if (!busy && PhoneStore.route(this@MainActivity) == "wear") updateFromStore()
            }
        }
    }
    override fun onPause() { ticker?.cancel(); super.onPause() }
    override fun onDestroy() { scope.cancel(); super.onDestroy() }

    private fun label(text: String, size: Float = 15f, color: Int = Color.LTGRAY, bold: Boolean = false): TextView = TextView(this).apply {
        this.text = text; textSize = size; setTextColor(color)
        if (bold) setTypeface(Typeface.DEFAULT, Typeface.BOLD)
        setPadding(0, dp(6), 0, dp(6))
    }
    private fun section(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(18), dp(12), dp(18), dp(12))
        background = GradientDrawable().apply { setColor(Color.rgb(18, 33, 46)); cornerRadius = dp(22).toFloat() }
        content.addView(this, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(16) })
    }
    private fun button(parent: LinearLayout, title: Int, action: () -> Unit) {
        parent.addView(Button(this).apply {
            setText(title); isAllCaps = false; setTextColor(Color.rgb(5, 24, 25))
            backgroundTintList = android.content.res.ColorStateList.valueOf(Color.rgb(37, 237, 171))
            setOnClickListener { if (!busy) action() }
        }, LinearLayout.LayoutParams(-1, -2))
    }
    private fun name(brand: WatchBrand) = getString(when (brand) {
        WatchBrand.SAMSUNG -> R.string.samsung
        WatchBrand.XIAOMI -> R.string.xiaomi
        WatchBrand.AMAZFIT -> R.string.amazfit
    })
    private fun formatTime(time: Long) = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT)
        .withLocale(resources.configuration.locales[0]).withZone(ZoneId.systemDefault()).format(Instant.ofEpochMilli(time))

    private fun render() {
        // Rebuild controls only when the selected source/connection changes.
        // Routine updates keep the ScrollView and its reading views in place.
        content.removeAllViews()
        content.addView(label("PulseTrack", 32f, Color.WHITE, true))
        content.addView(label(getString(R.string.pilot), 14f, Color.rgb(37, 237, 171)))
        content.addView(label(getString(R.string.scope_note)))
        val brand = PhoneStore.brand(this)
        val selection = section()
        selection.addView(label(getString(R.string.choose_brand), 19f, Color.WHITE, true))
        val brands = RadioGroup(this)
        WatchBrand.entries.forEach { candidate ->
            brands.addView(RadioButton(this).apply {
                id = View.generateViewId(); text = name(candidate); setTextColor(Color.WHITE)
                isChecked = candidate == brand
                setOnClickListener {
                    if (candidate != PhoneStore.brand(this@MainActivity) && !busy) {
                        if (PhoneStore.route(this@MainActivity) != null) {
                            AlertDialog.Builder(this@MainActivity).setMessage(R.string.change_source_note)
                                .setPositiveButton(R.string.continue_action) { _, _ -> disconnect { PhoneStore.select(this@MainActivity, candidate); render() } }
                                .setNegativeButton(R.string.cancel) { _, _ -> render() }.show()
                        } else { PhoneStore.select(this@MainActivity, candidate); render() }
                    }
                }
            })
        }
        selection.addView(brands)
        val route = PhoneStore.route(this)
        renderedRoute = route
        renderedBrand = brand
        val setup = section()
        setup.addView(label(getString(R.string.connection), 19f, Color.WHITE, true))
        if (BuildConfig.DEBUG && brand.supportsWearLink) button(setup, R.string.install_title) {
            startActivity(Intent().setClassName(packageName, "com.pulsetrack.phone.WatchInstallActivity"))
        }
        status = label(getString(R.string.not_connected))
        setup.addView(status)
        if (route == null) {
            if (brand.supportsWearLink) setup.addView(label(getString(R.string.wear_guide)))
            val consent = CheckBox(this).apply { setText(R.string.consent); setTextColor(Color.WHITE) }
            setup.addView(consent)
            if (brand.supportsWearLink) button(setup, R.string.find_watch) {
                if (consent.isChecked) discover() else status.setText(R.string.consent_required)
            }
            setup.addView(label(getString(R.string.vendor_guide)))
            button(setup, R.string.connect_health) {
                if (!consent.isChecked) status.setText(R.string.consent_required)
                else if (!health.available()) status.setText(R.string.health_unavailable)
                else {
                    PhoneStore.begin(this, "health")
                    permissionRequest.launch(HealthImport.permissions)
                }
            }
        } else {
            val snapshot = PhoneStore.snapshot(this)
            status.setText(if (route == "wear") {
                if (snapshot == null) R.string.waiting_watch else R.string.watch_responded
            } else R.string.health_route)
            if (route == "wear") setup.addView(label(getString(R.string.watch_permissions)))
            else {
                setup.addView(label(getString(R.string.vendor_dependency)))
                button(setup, R.string.health_permissions) { permissionRequest.launch(HealthImport.permissions) }
                if (health.supportsBackground()) button(setup, R.string.background_permission) {
                    permissionRequest.launch(setOf(HealthImport.BACKGROUND))
                }
                button(setup, R.string.health_settings) {
                    runCatching { startActivity(Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS)) }
                        .onFailure { status.setText(R.string.health_unavailable) }
                }
            }
            button(setup, R.string.refresh) { refresh() }
            button(setup, R.string.disconnect) {
                AlertDialog.Builder(this).setMessage(R.string.disconnect_note)
                    .setPositiveButton(R.string.disconnect) { _, _ -> disconnect() }
                    .setNegativeButton(R.string.cancel, null).show()
            }
        }
        val data = section()
        data.addView(label(getString(R.string.latest_data), 19f, Color.WHITE, true))
        noData = label(getString(R.string.no_data)).also { data.addView(it) }
        noExportedData = label(getString(R.string.no_exported_data)).also { data.addView(it) }
        device = label("", 16f, Color.WHITE).also { data.addView(it) }
        origin = label("", 12f).also { data.addView(it) }
        readingRows.clear()
        listOf(Triple("heartRate", R.string.heart_rate, "heartAt"), Triple("steps", R.string.steps, null),
            Triple("sleepMinutes", R.string.sleep, "sleepAt"), Triple("exerciseMinutes", R.string.exercise, "exerciseAt")).forEach { (key, title, timeKey) ->
            val value = label("", 20f, Color.WHITE, true).also { data.addView(it) }
            val detail = label("", 12f).also { data.addView(it) }
            readingRows.add(ReadingRow(key, title, timeKey, value, detail))
        }
        lastChecked = label("", 12f).also { data.addView(it) }
        automatic = label("", 12f).also { data.addView(it) }
        stepsAutomatic = label("", 12f).also { data.addView(it) }
        data.addView(label(getString(R.string.no_readiness), 13f))
        button(content, R.string.privacy) { startActivity(Intent(this, PrivacyActivity::class.java)) }
        updateReadings(force = true)
    }

    private fun TextView.showText(value: String?) {
        val nextVisibility = if (value == null) View.GONE else View.VISIBLE
        if (visibility != nextVisibility) visibility = nextVisibility
        if (value != null && text.toString() != value) text = value
    }

    private fun updateFromStore(force: Boolean = false) {
        if (renderedRoute != PhoneStore.route(this) || renderedBrand != PhoneStore.brand(this)) render()
        else updateReadings(force)
    }

    private fun updateReadings(force: Boolean = false) {
        val snapshot = PhoneStore.snapshot(this)
        val serialized = snapshot?.toString()
        val watchSteps = if (renderedRoute == "wear" && snapshot != null) PhoneStore.watchSteps(snapshot) else null
        val stepsCurrent = watchSteps?.isToday(System.currentTimeMillis(), snapshot?.optString("watchZone", watchSteps.zone) ?: watchSteps.zone) == true
        // Re-evaluate today's label at midnight even when no new packet has arrived.
        if (!force && serialized == renderedSnapshot && stepsCurrent == renderedStepsCurrent) return
        renderedSnapshot = serialized
        renderedStepsCurrent = stepsCurrent
        status.setText(when (renderedRoute) {
            "wear" -> if (snapshot == null) R.string.waiting_watch else R.string.watch_responded
            "health" -> R.string.health_route
            else -> R.string.not_connected
        })
        noData.showText(if (snapshot == null) getString(R.string.no_data) else null)
        noExportedData.showText(if (snapshot != null && renderedRoute == "health" &&
            readingRows.none { snapshot.has(it.key) }) getString(R.string.no_exported_data) else null)
        device.showText(snapshot?.optString("device")?.takeIf { it.isNotBlank() })
        origin.showText(snapshot?.optString("origin")?.takeIf { it.isNotBlank() }?.let { getString(R.string.data_source, it) })
        readingRows.forEach { row ->
            row.value.showText(if (snapshot == null) null else {
                val value = when {
                    row.key == "steps" && renderedRoute == "wear" -> if (stepsCurrent) watchSteps!!.count.toString() else "—"
                    snapshot.has(row.key) -> snapshot.optDouble(row.key).toInt().toString()
                    else -> "—"
                }
                getString(row.title) + "  " + value
            })
            row.detail.showText(when {
                snapshot == null -> null
                row.key == "steps" && renderedRoute == "wear" -> if (stepsCurrent) {
                    getString(R.string.watch_steps_time, watchSteps!!.day, formatTime(watchSteps.measuredAt), watchSteps.zone)
                } else getString(R.string.watch_steps_waiting)
                row.timeKey != null && snapshot.optLong(row.timeKey) > 0 -> formatTime(snapshot.getLong(row.timeKey))
                row.key == "steps" && snapshot.has("stepsDay") -> snapshot.getString("stepsDay")
                else -> null
            })
        }
        lastChecked.showText(snapshot?.let { getString(R.string.last_check, formatTime(it.optLong("receivedAt"))) })
        automatic.showText(snapshot?.let { getString(if (renderedRoute == "wear") {
            if (it.optBoolean("automatic")) R.string.auto_watch else R.string.auto_watch_off
        } else {
            if (it.optBoolean("background")) R.string.auto_health else R.string.auto_health_off
        }) })
        stepsAutomatic.showText(if (snapshot != null && renderedRoute == "wear") getString(
            if (snapshot.optBoolean("stepsAutomatic")) R.string.auto_steps_watch else R.string.auto_steps_watch_off) else null)
    }

    private fun discover() {
        busy = true; status.setText(R.string.searching)
        scope.launch {
            try {
                val nodes = Wearable.getNodeClient(this@MainActivity).connectedNodes.await()
                if (nodes.isEmpty()) status.setText(R.string.no_watch)
                else AlertDialog.Builder(this@MainActivity).setTitle(R.string.choose_watch)
                    .setItems(nodes.map { it.displayName }.toTypedArray()) { _, index ->
                        PhoneStore.begin(this@MainActivity, "wear", nodes[index].id)
                        render(); refresh()
                    }.show()
            } catch (_: Exception) { status.setText(R.string.link_failed) }
            finally { busy = false }
        }
    }

    private fun refresh() {
        if (busy || PhoneStore.route(this) == null) return
        busy = true
        scope.launch {
            try {
                if (PhoneStore.route(this@MainActivity) == "wear") WatchLink.start(this@MainActivity)
                else {
                    health.refresh()
                    if (health.supportsBackground() && HealthImport.BACKGROUND in health.granted()) HealthImportWorker.schedule(this@MainActivity)
                    else HealthImportWorker.cancel(this@MainActivity)
                }
                updateFromStore(force = true)
            } catch (_: Exception) { status.setText(R.string.refresh_failed) }
            finally { busy = false }
        }
    }

    private fun disconnect(after: () -> Unit = {}) {
        busy = true
        scope.launch {
            val watch = PhoneStore.route(this@MainActivity) == "wear"
            // Capture the credentials, then immediately reject any arriving cached samples locally.
            val node = PhoneStore.node(this@MainActivity)
            val session = PhoneStore.session(this@MainActivity)
            PhoneStore.clear(this@MainActivity)
            HealthImportWorker.cancel(this@MainActivity)
            val stopped = if (watch && node != null && session != null) runCatching {
                WatchLink.stop(this@MainActivity, node, session)
            }.isSuccess else true
            busy = false; after(); render()
            if (!stopped) status.setText(R.string.disconnect_offline)
        }
    }
}

class PrivacyActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(ScrollView(this).apply {
            addView(TextView(this@PrivacyActivity).apply {
                setText(R.string.privacy_text); textSize = 17f
                setPadding(28, 70, 28, 70)
            })
        })
    }
}
