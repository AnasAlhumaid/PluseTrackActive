package com.pulsetrack.phone

import android.content.Context
import android.content.pm.PackageManager
import io.github.muntashirakon.adb.AdbConnection
import io.github.muntashirakon.adb.PairingConnectionCtx
import org.bouncycastle.asn1.x500.X500Name
import org.bouncycastle.cert.jcajce.JcaX509CertificateConverter
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder
import org.bouncycastle.jce.provider.BouncyCastleProvider
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder
import java.io.Closeable
import java.io.File
import java.math.BigInteger
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.util.Date
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** Debug-only, fixed-purpose installer. No arbitrary destinations, shell text or APK picker. */
internal class WatchInstaller(private val context: Context) : Closeable {
    private val closed = AtomicBoolean(false)
    private val tunnel = AtomicReference<BoundedTunnel?>(null)
    private val connection = AtomicReference<AdbConnection?>(null)
    private var pairedHost: String? = null
    private var checkedModel: String? = null
    private var apk: File? = null
    private var apkVersion: Long = 0
    private val deadline = Executors.newSingleThreadScheduledExecutor { task ->
        Thread(task, "PulseTrack-install-timeout").apply { isDaemon = true }
    }

    fun pair(host: String, port: Int, code: String) {
        require(InstallRules.address(host) == host && port in 1..65535 && InstallRules.validCode(code))
        check(!closed.get())
        val identity = ProcessIdentity.value
        check(!closed.get())
        val timeout = deadline.schedule({ close() }, 35, TimeUnit.SECONDS)
        val bytes = code.toByteArray(Charsets.UTF_8)
        try {
            val relay = BoundedTunnel(host, port, false, 256 * 1024L)
            attach(relay)
            PairingConnectionCtx("127.0.0.1", relay.port, bytes, identity.first.private, identity.second, "PulseTrack pilot installer").use {
                it.start()
            }
            check(!closed.get())
            pairedHost = host
        } finally {
            bytes.fill(0)
            tunnel.getAndSet(null)?.close()
            timeout.cancel(false)
        }
    }

    /** Verify watch hardware and bundled APK before enabling the separate install confirmation. */
    fun inspect(host: String, port: Int): String {
        check(!closed.get() && pairedHost == host)
        require(InstallRules.address(host) == host && port in 1..65535)
        val file = unpackAndVerify()
        apk = file
        val relay = BoundedTunnel(host, port, true, file.length() * 4 + 1024 * 1024, idleTimeoutMs = 60_000)
        attach(relay)
        // Closes stalled opens, TLS, responses or an idle confirmation screen.
        deadline.schedule({ close() }, 180, TimeUnit.SECONDS)
        val identity = ProcessIdentity.value
        val client = AdbConnection.create("127.0.0.1", relay.port, identity.first.private, identity.second, 35)
        connection.set(client)
        if (closed.get()) { client.close(); error("Closed") }
        client.setDeviceName("PulseTrack pilot installer")
        check(client.connect(12, TimeUnit.SECONDS, true))
        requireWatch(client)
        val modelReply = read(client, InstallRules.WATCH_MODEL, 256)
        check(modelReply.exitCode == 0 && modelReply.stderr.isBlank())
        val model = modelReply.stdout.trim().filter { !it.isISOControl() }.take(100)
        check(model.isNotBlank())
        checkedModel = model
        return model
    }

    fun install(onProgress: (Int) -> Unit) {
        check(!closed.get() && checkedModel != null)
        val client = connection.get() ?: error("Not connected")
        val file = apk ?: error("No bundled APK")
        check(!closed.get())
        // Repeat the feature check immediately before writing bytes. Never install on a phone.
        requireWatch(client)
        client.open(InstallRules.installCommand(file.length())).use { stream ->
            val output = stream.openOutputStream()
            var sent = 0L
            var lastPercent = -1
            file.inputStream().use { input ->
                val buffer = ByteArray(32 * 1024)
                while (true) {
                    check(!closed.get())
                    val count = input.read(buffer)
                    if (count < 0) break
                    output.write(buffer, 0, count)
                    sent += count
                    val percent = (sent * 100 / file.length()).toInt()
                    if (percent != lastPercent) { onProgress(percent); lastPercent = percent }
                }
            }
            output.flush()
            // -S gives the exact stdin size. Closing output early would close the entire ADB stream.
            val reply = AdbResponses.installLine(BufferedAdbInput(stream), 4096)
            if (!InstallRules.succeeded(reply)) throw InstallRejected(
                if (reply.contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE")) "signature"
                else if (reply.contains("INSTALL_FAILED_VERSION_DOWNGRADE")) "version" else "unknown")
        }
        val installed = read(client, InstallRules.INSTALLED_PACKAGE, 16 * 1024)
        check(installed.exitCode == 0 && installed.stderr.isBlank() && InstallRules.verifiedVersion(installed.stdout, apkVersion))
    }

    private fun unpackAndVerify(): File {
        val destination = File(context.cacheDir, "pulsetrack-bundled-watch.apk")
        apk = destination
        context.assets.open("pulsetrack-watch.apk").use { input ->
            destination.outputStream().use { output ->
                val buffer = ByteArray(32 * 1024)
                var bytes = 0L
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    bytes += count
                    require(bytes <= InstallRules.MAX_APK_BYTES)
                    output.write(buffer, 0, count)
                }
            }
        }
        if (closed.get()) { destination.delete(); error("Closed") }
        require(destination.length() in 1..InstallRules.MAX_APK_BYTES)
        val flags = PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_CONFIGURATIONS
        @Suppress("DEPRECATION")
        val archive = context.packageManager.getPackageArchiveInfo(destination.path, flags) ?: error("Invalid bundled APK")
        check(archive.packageName == context.packageName)
        check(archive.reqFeatures?.any { it.name == "android.hardware.type.watch" } == true)
        @Suppress("DEPRECATION")
        val phone = context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        fun hashes(info: android.content.pm.PackageInfo) = info.signingInfo?.apkContentsSigners?.map {
            MessageDigest.getInstance("SHA-256").digest(it.toByteArray()).joinToString("") { byte -> "%02x".format(byte) }
        }?.toSet().orEmpty()
        val expected = hashes(phone)
        check(expected.isNotEmpty() && hashes(archive) == expected)
        apkVersion = archive.longVersionCode
        return destination
    }

    private fun read(client: AdbConnection, service: String, limit: Int): ShellReply {
        // Only these three read-only services can enter this helper.
        require(service in setOf(InstallRules.WATCH_FEATURES, InstallRules.WATCH_MODEL, InstallRules.INSTALLED_PACKAGE))
        return client.open(service).use { AdbResponses.shell(BufferedAdbInput(it), limit) }
    }
    private fun requireWatch(client: AdbConnection) {
        val reply = try { read(client, InstallRules.WATCH_FEATURES, 256) }
        catch (_: java.io.IOException) { throw DeviceCheckFailed() }
        when (InstallRules.watchCheck(reply.stdout, reply.stderr, reply.exitCode)) {
            true -> Unit
            false -> throw NotAWatch()
            null -> throw DeviceCheckFailed()
        }
    }
    private fun attach(relay: BoundedTunnel) {
        tunnel.getAndSet(relay)?.close()
        if (closed.get()) { relay.close(); error("Closed") }
    }
    override fun close() {
        if (!closed.compareAndSet(false, true)) return
        tunnel.getAndSet(null)?.close() // Unblock network reads before closing the library connection.
        val client = connection.getAndSet(null)
        if (client != null) Thread({ runCatching { client.close() } }, "PulseTrack-close-ADB").apply { isDaemon = true }.start()
        deadline.shutdownNow()
        apk?.delete() // Only our fixed app-cache copy, not any user-selected file.
    }

    class NotAWatch : Exception()
    class DeviceCheckFailed : Exception()
    class InstallRejected(val reason: String) : Exception()

}

/** This library caches its TLS identity; keep ONE identity per process, never on disk. */
private object ProcessIdentity {
    val value: Pair<java.security.KeyPair, X509Certificate> by lazy {
        val provider = BouncyCastleProvider()
        val random = SecureRandom()
        val key = KeyPairGenerator.getInstance("RSA").apply { initialize(2048, random) }.generateKeyPair()
        val name = X500Name("CN=PulseTrack pilot installer")
        val certificate = JcaX509v3CertificateBuilder(name, BigInteger(128, random),
            Date(System.currentTimeMillis() - 60_000), Date(System.currentTimeMillis() + 24 * 60 * 60 * 1000), name, key.public)
            .build(JcaContentSignerBuilder("SHA256withRSA").setProvider(provider).build(key.private))
        key to JcaX509CertificateConverter().setProvider(provider).getCertificate(certificate)
    }
}
