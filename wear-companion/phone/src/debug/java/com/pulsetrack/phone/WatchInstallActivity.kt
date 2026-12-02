package com.pulsetrack.phone

import android.app.AlertDialog
import android.graphics.Color
import android.graphics.Typeface
import android.os.Bundle
import android.text.InputFilter
import android.text.InputType
import android.view.View
import android.view.WindowManager
import android.widget.*
import androidx.activity.ComponentActivity
import kotlinx.coroutines.*

/** Never exported, never included in a release build, and never restores pairing secrets. */
class WatchInstallActivity : ComponentActivity() {
    private enum class Stage { START, PAIRED, CHECKED, INSTALLING, DONE }
    private var stage = Stage.START
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var operation: Job? = null
    private lateinit var installer: WatchInstaller
    private lateinit var content: LinearLayout
    private lateinit var status: TextView
    private lateinit var host: EditText
    private lateinit var pairingPort: EditText
    private lateinit var pin: EditText
    private lateinit var connectPort: EditText
    private lateinit var consent: CheckBox
    private var pairedAddress = ""
    private var previousPairPort = 0
    private var model = ""
    private var busy = false
    private var stopped = false
    private var lastMessage = R.string.install_intro
    private var generation = 0
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        installer = WatchInstaller(applicationContext)
        render()
    }
    override fun onStart() {
        super.onStart()
        if (stopped && stage != Stage.DONE) {
            stopped = false
            installer = WatchInstaller(applicationContext)
            stage = Stage.START; busy = false
            lastMessage = R.string.install_session_lost
            render()
        }
    }
    override fun onStop() {
        // Do not keep an ADB connection operating in the background.
        operation?.cancel()
        generation++
        installer.close()
        stopped = true
        super.onStop()
    }
    override fun onDestroy() { installer.close(); scope.cancel(); super.onDestroy() }

    private fun text(value: String, size: Float = 15f, bold: Boolean = false): TextView = TextView(this).apply {
        text = value; textSize = size; setTextColor(Color.WHITE)
        if (bold) setTypeface(Typeface.DEFAULT, Typeface.BOLD)
        setPadding(0, dp(8), 0, dp(8))
    }
    private fun text(resource: Int) { content.addView(text(getString(resource))) }
    private fun button(title: Int, enabled: Boolean = true, always: Boolean = false, action: () -> Unit) {
        content.addView(Button(this).apply {
            setText(title); isAllCaps = false; isEnabled = enabled
            setOnClickListener { if (!busy || always) action() }
        }, LinearLayout.LayoutParams(-1, -2))
    }
    private fun field(hint: Int, numeric: Boolean, secret: Boolean = false): EditText = EditText(this).apply {
        setHint(hint); setTextColor(Color.WHITE); setHintTextColor(Color.LTGRAY)
        isSaveEnabled = false; importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
        setSingleLine(); textDirection = View.TEXT_DIRECTION_LTR
        inputType = if (secret) InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD
            else if (numeric) InputType.TYPE_CLASS_NUMBER else InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        filters = arrayOf(InputFilter.LengthFilter(if (secret) 6 else if (numeric) 5 else 15))
        content.addView(this, LinearLayout.LayoutParams(-1, -2))
    }

    private fun render() {
        content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; setPadding(dp(22), dp(22), dp(22), dp(30))
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
        }
        setContentView(ScrollView(this).apply {
            setBackgroundColor(Color.rgb(5, 15, 25)); addView(content)
            setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
                view.setPadding(0, bars.top, 0, bars.bottom); insets
            }
        })
        content.addView(text(getString(R.string.install_title), 25f, true))
        text(R.string.install_security)
        status = text(getString(lastMessage)).apply { setTextColor(Color.rgb(37, 237, 171)) }
        content.addView(status)
        if (stage == Stage.DONE) {
            text(R.string.install_cleanup)
            text(R.string.install_next)
            button(R.string.install_back) { finish() }
            return
        }
        if (stage == Stage.START) {
            text(R.string.install_step_one)
            text(R.string.install_pairing_guide)
            host = field(R.string.install_host, numeric = false)
            pairingPort = field(R.string.install_pair_port, numeric = true)
            pin = field(R.string.install_pin, numeric = true, secret = true)
            consent = CheckBox(this).apply { setText(R.string.install_consent); setTextColor(Color.WHITE); isSaveEnabled = false }
            content.addView(consent)
            button(R.string.install_pair) { pair() }
        } else if (stage == Stage.PAIRED) {
            content.addView(text(getString(R.string.install_paired_address, pairedAddress)))
            text(R.string.install_step_two)
            text(R.string.install_connect_guide)
            connectPort = field(R.string.install_connect_port, numeric = true)
            button(R.string.install_check) { inspect() }
        } else if (stage == Stage.CHECKED) {
            content.addView(text(getString(R.string.install_target, model, pairedAddress), 20f, true))
            text(R.string.install_step_three)
            text(R.string.install_fixed_package)
            button(R.string.install_confirm) {
                AlertDialog.Builder(this).setTitle(R.string.install_confirm)
                    .setMessage(getString(R.string.install_final_confirmation, model, pairedAddress))
                    .setPositiveButton(R.string.install_confirm) { _, _ -> install() }
                    .setNegativeButton(R.string.cancel, null).show()
            }
        }
        button(R.string.install_reset, always = true) { reset() }
        button(R.string.install_back, always = true) { finish() }
        text(R.string.install_cleanup)
        button(R.string.install_licenses) {
            val licenses = listOf("NOTICE.txt", "libadb-COPYING.txt", "Apache-2.0.txt", "BSD-3-Clause.txt", "MIT.txt", "BouncyCastle-LICENSE.txt")
            val details = licenses.joinToString("\n\n") { file -> assets.open("licenses/$file").bufferedReader().use { it.readText() } }
            AlertDialog.Builder(this).setTitle(R.string.install_licenses)
                .setView(ScrollView(this).apply { addView(text(details, 12f)) })
                .setPositiveButton(android.R.string.ok, null).show()
        }
    }

    private fun pair() {
        if (!consent.isChecked) { status.setText(R.string.install_consent_required); return }
        val address = InstallRules.address(host.text.toString())
        val port = InstallRules.port(pairingPort.text.toString())
        val code = pin.text.toString()
        if (address == null || port == null || !InstallRules.validCode(code)) {
            status.setText(R.string.install_invalid_pair); return
        }
        // No PIN is restored, persisted, put into a command, logged or sent to a server.
        pin.setText("")
        runOperation(R.string.install_pairing) {
            withContext(Dispatchers.IO) { installer.pair(address, port, code) }
            pairedAddress = address; previousPairPort = port; stage = Stage.PAIRED
            lastMessage = R.string.install_pair_success; render()
        }
    }
    private fun inspect() {
        val port = InstallRules.port(connectPort.text.toString())
        if (port == null || port == previousPairPort) { status.setText(R.string.install_invalid_connect); return }
        runOperation(R.string.install_checking) {
            model = withContext(Dispatchers.IO) { installer.inspect(pairedAddress, port) }
            stage = Stage.CHECKED; lastMessage = R.string.install_watch_verified; render()
        }
    }
    private fun install() {
        stage = Stage.INSTALLING
        runOperation(R.string.install_transferring) {
            val installGeneration = generation
            withContext(Dispatchers.IO) {
                installer.install { percent -> scope.launch {
                    if (generation == installGeneration && stage == Stage.INSTALLING && !stopped) {
                        status.text = getString(R.string.install_progress, percent)
                    }
                } }
            }
            installer.close()
            stage = Stage.DONE; lastMessage = R.string.install_success; render()
        }
    }
    private fun runOperation(message: Int, action: suspend () -> Unit) {
        if (busy) return
        val current = ++generation
        busy = true; status.setText(message)
        operation = scope.launch {
            try { action() }
            catch (cancel: CancellationException) { throw cancel }
            catch (error: Exception) {
                installer.close()
                lastMessage = when (error) {
                    is WatchInstaller.NotAWatch -> R.string.install_not_watch
                    is WatchInstaller.DeviceCheckFailed -> R.string.install_check_failed
                    is WatchInstaller.InstallRejected -> when (error.reason) {
                        "signature" -> R.string.install_signature_error
                        "version" -> R.string.install_version_error
                        else -> R.string.install_failed
                    }
                    else -> R.string.install_failed
                }
                stage = Stage.START; installer = WatchInstaller(applicationContext)
                render()
            }
            finally { if (generation == current) busy = false }
        }
    }
    private fun reset() {
        generation++; operation?.cancel(); busy = false
        installer.close(); installer = WatchInstaller(applicationContext)
        pairedAddress = ""; previousPairPort = 0; model = ""
        stage = Stage.START; lastMessage = R.string.install_intro; render()
    }
}
