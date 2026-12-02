package com.pulsetrack.phone

import java.io.Closeable
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.concurrent.thread

/** Bounds upstream library socket lifetime without changing its TLS/SPAKE2 implementation.
 * TLS remains end-to-end between the library and the chosen watch through this byte relay.
 */
internal class BoundedTunnel(
    host: String, remotePort: Int, private val requireStls: Boolean,
    private val byteLimit: Long, idleTimeoutMs: Int = 20_000
) : Closeable {
    private val closed = AtomicBoolean(false)
    private val total = AtomicLong(0)
    private val remote = Socket()
    private val server = ServerSocket()
    @Volatile private var local: Socket? = null
    val port: Int get() = server.localPort

    init {
        try {
            remote.connect(InetSocketAddress(host, remotePort), 8_000)
            remote.soTimeout = idleTimeoutMs
            remote.tcpNoDelay = true
            server.bind(InetSocketAddress(InetAddress.getByName("127.0.0.1"), 0), 1)
            server.soTimeout = 10_000
            thread(name = "PulseTrack-ADB-relay", isDaemon = true) {
                try {
                    val client = server.accept()
                    local = client
                    if (closed.get()) { client.close(); return@thread }
                    client.soTimeout = idleTimeoutMs; client.tcpNoDelay = true
                    thread(name = "PulseTrack-ADB-send", isDaemon = true) { relay(client, remote, false) }
                    relay(remote, client, requireStls)
                } catch (_: Exception) { close() }
            }
        } catch (error: Exception) { close(); throw error }
    }
    private fun relay(source: Socket, target: Socket, checkStls: Boolean) {
        try {
            val input = source.getInputStream()
            val output = target.getOutputStream()
            if (checkStls) {
                val first = ByteArray(4)
                var position = 0
                while (position < first.size) {
                    val read = input.read(first, position, first.size - position)
                    if (read < 0) throw IOException("ADB TLS handshake missing")
                    position += read
                }
                // Never fall back to legacy unauthenticated/plain TCP ADB.
                if (!first.contentEquals(byteArrayOf(83, 84, 76, 83))) throw IOException("TLS required")
                output.write(first)
            }
            val buffer = ByteArray(16 * 1024)
            while (!closed.get()) {
                val read = input.read(buffer)
                if (read < 0) break
                if (total.addAndGet(read.toLong()) > byteLimit) throw IOException("Transfer limit")
                output.write(buffer, 0, read); output.flush()
            }
        } catch (_: Exception) { /* No IP, pairing code, key, command output or health data logs. */ }
        finally { close() }
    }
    override fun close() {
        if (!closed.compareAndSet(false, true)) return
        runCatching { local?.close() }; runCatching { remote.close() }; runCatching { server.close() }
    }
}
