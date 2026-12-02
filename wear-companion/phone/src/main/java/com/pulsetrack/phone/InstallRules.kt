package com.pulsetrack.phone

/** The installer accepts literal RFC1918 IPv4 only: no DNS, URLs, loopback or shell input. */
object InstallRules {
    const val MAX_APK_BYTES = 64L * 1024 * 1024
    const val WATCH_FEATURES = "shell,v2,raw:cmd package has-feature android.hardware.type.watch"
    const val WATCH_MODEL = "shell,v2,raw:getprop ro.product.model"
    const val INSTALLED_PACKAGE = "shell,v2,raw:cmd package list packages --show-versioncode com.pulsetrack.companion"

    fun address(input: String): String? {
        val parts = input.trim().split('.')
        if (parts.size != 4 || parts.any { !Regex("^(0|[1-9][0-9]{0,2})$").matches(it) }) return null
        val octets = parts.map { it.toInt() }
        if (octets.any { it !in 0..255 } || octets.last() !in 1..254) return null
        val private = octets[0] == 10 || (octets[0] == 172 && octets[1] in 16..31) ||
            (octets[0] == 192 && octets[1] == 168)
        return input.trim().takeIf { private }
    }
    fun port(input: String): Int? = input.trim().takeIf { Regex("^[0-9]{1,5}$").matches(it) }
        ?.toIntOrNull()?.takeIf { it in 1..65535 }
    fun validCode(input: String) = Regex("^[0-9]{6}$").matches(input)
    fun watchCheck(stdout: String, stderr: String, exitCode: Int): Boolean? = when {
        stderr.isNotBlank() -> null
        stdout.trim() == "true" && exitCode == 0 -> true
        stdout.trim() == "false" && exitCode in 0..1 -> false
        else -> null
    }
    fun installCommand(length: Long): String {
        require(length in 1..MAX_APK_BYTES)
        return "exec:cmd package install -r -S $length"
    }
    fun succeeded(response: String) = response.trim() == "Success"
    fun verifiedVersion(response: String, version: Long) = response.lineSequence().any {
        it.trim() == "package:com.pulsetrack.companion versionCode:$version"
    }
}
