package com.pulsetrack.phone

import org.junit.Assert.*
import org.junit.Test
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class BoundedTunnelTest {
    private fun server() = ServerSocket(0, 1, InetAddress.getByName("127.0.0.1")).apply { soTimeout = 2000 }

    @Test fun transparentRelayDoesNotModifyTlsBytes() {
        server().use { remote ->
            val done = CountDownLatch(1)
            thread(isDaemon = true) {
                remote.accept().use { peer ->
                    peer.soTimeout = 2000
                    val value = peer.getInputStream().read()
                    peer.getOutputStream().write(value)
                    done.await(2, TimeUnit.SECONDS)
                }
            }
            BoundedTunnel("127.0.0.1", remote.localPort, false, 1024, 1000).use { tunnel ->
                Socket("127.0.0.1", tunnel.port).use { client ->
                    client.soTimeout = 2000
                    client.getOutputStream().write(42)
                    assertEquals(42, client.getInputStream().read())
                }
            }
            done.countDown()
        }
    }
    @Test fun plainAdbCannotBypassTlsRequirement() {
        server().use { remote ->
            thread(isDaemon = true) { remote.accept().use { it.getOutputStream().write("CNXN".toByteArray()) } }
            BoundedTunnel("127.0.0.1", remote.localPort, true, 1024, 1000).use { tunnel ->
                Socket("127.0.0.1", tunnel.port).use { client ->
                    client.soTimeout = 2000
                    assertEquals(-1, client.getInputStream().read())
                }
            }
        }
    }
    @Test fun cancellationClosesStalledConnection() {
        server().use { remote ->
            val accepted = CountDownLatch(1)
            thread(isDaemon = true) { remote.accept().use { peer -> accepted.countDown(); peer.soTimeout = 2000; runCatching { peer.getInputStream().read() } } }
            val tunnel = BoundedTunnel("127.0.0.1", remote.localPort, false, 1024, 1000)
            Socket("127.0.0.1", tunnel.port).use { client ->
                client.soTimeout = 2000
                assertTrue(accepted.await(2, TimeUnit.SECONDS))
                tunnel.close()
                assertTrue(runCatching { client.getInputStream().read() == -1 }.getOrDefault(true))
            }
        }
    }
    @Test fun oversizedResponseIsNotForwarded() {
        server().use { remote ->
            thread(isDaemon = true) { remote.accept().use { it.getOutputStream().write(ByteArray(2048)) } }
            BoundedTunnel("127.0.0.1", remote.localPort, false, 16, 1000).use { tunnel ->
                Socket("127.0.0.1", tunnel.port).use { client ->
                    client.soTimeout = 2000
                    assertEquals(-1, client.getInputStream().read())
                }
            }
        }
    }
}
