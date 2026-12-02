package com.pulsetrack.phone

import io.github.muntashirakon.adb.AdbStream
import java.io.ByteArrayOutputStream
import java.io.EOFException
import java.io.IOException
import java.io.InputStream

internal data class ShellReply(val stdout: String, val stderr: String, val exitCode: Int)

/** Shell v2 has explicit channel lengths and exit status: never infer success from socket EOF. */
internal object AdbResponses {
    fun shell(input: InputStream, limit: Int): ShellReply {
        val out = ByteArrayOutputStream()
        val err = ByteArrayOutputStream()
        repeat(1024) {
            val header = exact(input, 5)
            val id = header[0].toInt() and 255
            val length = (1..4).fold(0L) { n, i -> n or ((header[i].toLong() and 255) shl ((i - 1) * 8)) }
            if (length > limit || out.size() + err.size() + length > limit) throw IOException("Response limit")
            val payload = exact(input, length.toInt())
            when (id) {
                1 -> out.write(payload)
                2 -> err.write(payload)
                3 -> {
                    if (payload.size !in setOf(1, 4)) throw IOException("Invalid exit frame")
                    val code = payload.indices.fold(0L) { n, i -> n or ((payload[i].toLong() and 255) shl (i * 8)) }
                    if (code > 255) throw IOException("Invalid exit status")
                    return ShellReply(out.toString("UTF-8"), err.toString("UTF-8"), code.toInt())
                }
                else -> throw IOException("Unexpected shell channel")
            }
        }
        throw IOException("Frame limit")
    }

    /** Package install's exec service returns a newline-terminated status, followed by a
     * separate shell-v2 package/version verification. Do not wait for buggy library EOF.
     */
    fun installLine(input: InputStream, limit: Int): String {
        val output = ByteArrayOutputStream()
        repeat(limit) {
            val byte = exact(input, 1)[0]
            output.write(byte.toInt())
            if (byte.toInt() == 10) return output.toString("UTF-8")
        }
        throw IOException("Status limit")
    }

    private fun exact(input: InputStream, count: Int): ByteArray {
        val bytes = ByteArray(count)
        var offset = 0
        while (offset < count) {
            val read = input.read(bytes, offset, count - offset)
            if (read < 0) throw EOFException("Incomplete shell response")
            if (read == 0) throw IOException("Empty read")
            offset += read
        }
        return bytes
    }
}

/** libadb's InputStream checks isClosed BEFORE draining its buffered payload. The underlying
 * stream drains that payload first, so use it directly and stop on an explicit protocol end.
 */
internal class BufferedAdbInput(private val stream: AdbStream) : InputStream() {
    override fun read(bytes: ByteArray, offset: Int, length: Int): Int = stream.read(bytes, offset, length)
    override fun read(): Int {
        val bytes = ByteArray(1)
        return if (read(bytes, 0, 1) < 0) -1 else bytes[0].toInt() and 255
    }
}
