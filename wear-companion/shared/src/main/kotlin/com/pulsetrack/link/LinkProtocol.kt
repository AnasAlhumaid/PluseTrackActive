package com.pulsetrack.link

/** No Android dependencies: validation is shared by both apps and unit tested. */
object LinkProtocol {
    const val VERSION = 1
    const val START = "/pulsetrack/v1/start"
    const val STOP = "/pulsetrack/v1/stop"
    const val SNAPSHOT = "/pulsetrack/v1/snapshot"
    const val MAX_AGE_MS = 7L * 24 * 60 * 60 * 1000

    fun validSession(value: String) = Regex("^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$").matches(value)
    fun validHeartRate(value: Double, measuredAt: Long, now: Long) =
        value.isFinite() && value in 20.0..250.0 && measuredAt > 0 &&
            measuredAt >= now - MAX_AGE_MS && measuredAt <= now + 5 * 60 * 1000

    fun accepts(expectedNode: String?, expectedSession: String?, node: String, session: String) =
        expectedNode != null && expectedSession != null && expectedNode == node &&
            expectedSession == session && validSession(session)

    fun shouldReplace(oldTime: Long?, newTime: Long) = oldTime == null || newTime > oldTime
}

enum class WatchBrand(val origin: String) {
    SAMSUNG("com.sec.android.app.shealth"),
    XIAOMI("com.xiaomi.wearable"),
    AMAZFIT("com.huami.watch.hmwatchmanager");

    val supportsWearLink: Boolean get() = this != AMAZFIT
    fun acceptsOrigin(packageName: String) = origin == packageName
}
