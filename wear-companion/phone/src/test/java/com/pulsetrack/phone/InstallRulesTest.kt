package com.pulsetrack.phone

import org.junit.Assert.*
import org.junit.Test

class InstallRulesTest {
    @Test fun permitsOnlyLiteralPrivateWifiAddresses() {
        listOf("192.168.1.50", "10.0.2.15", "172.16.5.4", "172.31.255.254").forEach { assertEquals(it, InstallRules.address(it)) }
        listOf("127.0.0.1", "0.0.0.0", "8.8.8.8", "169.254.1.2", "172.32.1.1", "localhost", "::1",
            "192.168.1.255", "192.168.1.0", "192.168.001.2", "192.168.1.999", "https://192.168.1.2", "192.168.1.2;id").forEach {
            assertNull(it, InstallRules.address(it))
        }
    }
    @Test fun rejectsNonNumericPortsAndShellText() {
        assertEquals(65535, InstallRules.port("65535"))
        listOf("0", "65536", "-1", "1;id", "4444\nreboot", "1.5", "١٢٣٤").forEach { assertNull(InstallRules.port(it)) }
    }
    @Test fun codeMustBeSixAsciiDigits() {
        assertTrue(InstallRules.validCode("012345"))
        listOf("12345", "1234567", "12345;", " 123456", "١٢٣٤٥٦").forEach { assertFalse(InstallRules.validCode(it)) }
    }
    @Test fun onlyAnExplicitSuccessfulFeatureQueryCanApproveAWatch() {
        assertEquals(true, InstallRules.watchCheck("true\n", "", 0))
        assertEquals(false, InstallRules.watchCheck("false\n", "", 1))
        assertNull(InstallRules.watchCheck("", "", 0))
        assertNull(InstallRules.watchCheck("true", "Permission denied", 1))
        assertNull(InstallRules.watchCheck("true", "", 1))
        assertNull(InstallRules.watchCheck("true\nfalse", "", 0))
    }
    @Test fun commandCanOnlyContainValidatedApkSizeAndFixedUpdateFlags() {
        assertEquals("exec:cmd package install -r -S 1234", InstallRules.installCommand(1234))
        assertFalse(InstallRules.installCommand(1234).contains(" -d"))
        assertFalse(InstallRules.installCommand(1234).contains("uninstall"))
        listOf(0L, -1L, InstallRules.MAX_APK_BYTES + 1).forEach {
            assertThrows(IllegalArgumentException::class.java) { InstallRules.installCommand(it) }
        }
    }
    @Test fun transferCompletionIsNotInstallSuccess() {
        assertFalse(InstallRules.succeeded("100%"))
        assertFalse(InstallRules.succeeded("Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE]"))
        assertFalse(InstallRules.succeeded("Success\nFailure"))
        assertTrue(InstallRules.succeeded("Success\n"))
    }
    @Test fun installedPackageAndVersionMustBothMatch() {
        assertTrue(InstallRules.verifiedVersion("package:com.pulsetrack.companion versionCode:2\n", 2))
        assertFalse(InstallRules.verifiedVersion("package:com.pulsetrack.companion versionCode:1", 2))
        assertFalse(InstallRules.verifiedVersion("package:com.other.app versionCode:2", 2))
    }
}
