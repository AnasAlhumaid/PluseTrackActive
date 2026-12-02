package com.pulsetrack.phone

import io.github.muntashirakon.adb.AdbStream
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ConcurrentLinkedQueue

class AdbResponsesTest {
    private fun frame(id: Int, payload: ByteArray) = ByteBuffer.allocate(5 + payload.size)
        .order(ByteOrder.LITTLE_ENDIAN).put(id.toByte()).putInt(payload.size).put(payload).array()
    private fun frame(id: Int, value: String) = frame(id, value.toByteArray())

    @Test fun detectsWatchFromExplicitResultWithoutWaitingForEof() {
        val bytes = frame(1, "true\n") + frame(3, byteArrayOf(0))
        val input = object : ByteArrayInputStream(bytes) {
            override fun read(buffer: ByteArray, off: Int, len: Int): Int {
                if (available() == 0) throw AssertionError("Must stop at shell exit, not wait for EOF")
                return super.read(buffer, off, minOf(len, 2))
            }
        }
        val reply = AdbResponses.shell(input, 256)
        assertEquals(true, InstallRules.watchCheck(reply.stdout, reply.stderr, reply.exitCode))
    }
    @Test fun failedQueryIsNotMistakenForANonWatch() {
        val reply = AdbResponses.shell(ByteArrayInputStream(frame(2, "Permission denied\n") + frame(3, byteArrayOf(1))), 256)
        assertNull(InstallRules.watchCheck(reply.stdout, reply.stderr, reply.exitCode))
    }
    @Test fun realPhoneResponseStillRefusesInstallation() {
        val reply = AdbResponses.shell(ByteArrayInputStream(frame(1, "false\n") + frame(3, byteArrayOf(1))), 256)
        assertEquals(false, InstallRules.watchCheck(reply.stdout, reply.stderr, reply.exitCode))
    }
    @Test fun handlesLongSplitOutputAndFourByteExit() {
        val body = "x".repeat(2048)
        val reply = AdbResponses.shell(ByteArrayInputStream(frame(1, body) + frame(1, "tail") + frame(3, byteArrayOf(0, 0, 0, 0))), 4096)
        assertEquals(body + "tail", reply.stdout)
    }
    @Test fun rejectsTruncatedOversizedAndUnknownFrames() {
        listOf(frame(1, "true").dropLast(1).toByteArray(), frame(7, "x"), frame(1, "x".repeat(300)),
            frame(3, byteArrayOf()), frame(3, byteArrayOf(0, 1, 0, 0))).forEach { bytes ->
            assertThrows(IOException::class.java) { AdbResponses.shell(ByteArrayInputStream(bytes), 256) }
        }
    }
    @Test fun installStatusStopsAtTheLineBoundary() {
        val input = object : ByteArrayInputStream("Success\n".toByteArray()) {
            override fun read(b: ByteArray, off: Int, len: Int): Int {
                if (available() == 0) throw AssertionError("Must not wait for exec socket EOF")
                return super.read(b, off, len)
            }
        }
        assertTrue(InstallRules.succeeded(AdbResponses.installLine(input, 128)))
        assertThrows(IOException::class.java) { AdbResponses.installLine(ByteArrayInputStream("Success".toByteArray()), 128) }
    }
    @Test fun drainsActualLibraryBufferEvenAfterPeerClose() {
        // Test-only construction of a library stream with a pending buffered response. No socket,
        // ADB connection, command or hardware is involved. Reproduces the actual upstream race.
        val unsafeType = Class.forName("sun.misc.Unsafe")
        val unsafeField = unsafeType.getDeclaredField("theUnsafe").apply { isAccessible = true }
        val unsafe = unsafeField.get(null)
        val stream = unsafeType.getMethod("allocateInstance", Class::class.java).invoke(unsafe, AdbStream::class.java) as AdbStream
        fun field(name: String, value: Any) {
            AdbStream::class.java.getDeclaredField(name).apply { isAccessible = true }.set(stream, value)
        }
        val payload = frame(1, "true\n") + frame(3, byteArrayOf(0))
        field("mReadBuffer", ByteBuffer.wrap(payload))
        field("mReadQueue", ConcurrentLinkedQueue<ByteArray>())
        field("mIsClosed", true)
        assertEquals(-1, stream.openInputStream().read(ByteArray(5))) // Old path loses buffered bytes.
        val reply = AdbResponses.shell(BufferedAdbInput(stream), 256)
        assertEquals(true, InstallRules.watchCheck(reply.stdout, reply.stderr, reply.exitCode))
    }
}
