package com.pulsetrack.companion

import android.content.Context
import android.os.Build
import android.net.Uri
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import com.pulsetrack.link.LinkProtocol
import com.pulsetrack.link.DailySteps
import kotlinx.coroutines.tasks.await
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId

/** Opt-in local Android route. It never uses Firebase and cannot run alongside cloud collection. */
object LocalPhoneLink {
    private fun prefs(context: Context) = context.getSharedPreferences("local-phone", Context.MODE_PRIVATE)
    fun enabled(context: Context) = prefs(context).getBoolean("consent", false)
    fun bound(context: Context) = enabled(context) && prefs(context).contains("node")
    fun approve(context: Context) { check(prefs(context).edit().putBoolean("consent", true).commit()) }

    @Synchronized fun start(context: Context, node: String, session: String, issuedAt: Long) {
        val saved = prefs(context)
        if (!enabled(context) || !LinkProtocol.validSession(session) ||
            issuedAt < saved.getLong("issuedAt", 0) ||
            (saved.contains("node") && saved.getString("node", null) != node)) return
        val edit = saved.edit().putString("node", node).putString("session", session).putLong("issuedAt", issuedAt)
        if (saved.getString("session", null) != session) {
            edit.remove("bpm").remove("measuredAt")
                .remove("steps").remove("stepsStart").remove("stepsAt").remove("stepsZone")
                .putLong("sinceAt", System.currentTimeMillis())
        }
        check(edit.commit())
        SyncWorker.flush(context)
    }

    @Synchronized fun record(context: Context, bpm: Double, time: Instant): Boolean {
        if (!bound(context) || !LinkProtocol.validHeartRate(bpm, time.toEpochMilli(), System.currentTimeMillis())) return false
        val saved = prefs(context)
        if (time.toEpochMilli() < saved.getLong("sinceAt", 0)) return false
        if (time.toEpochMilli() <= saved.getLong("measuredAt", 0)) return false
        check(saved.edit().putString("bpm", bpm.toString()).putLong("measuredAt", time.toEpochMilli()).commit())
        return true
    }

    @Synchronized fun recordSteps(context: Context, count: Long, startAt: Long, measuredAt: Long, zone: String): Boolean {
        if (!bound(context) || !CompanionStorage.stepsAutomatic(context) || !HeartMonitoring.hasStepsPermission(context)) return false
        val reading = DailySteps.create(count, startAt, measuredAt, zone, System.currentTimeMillis()) ?: return false
        val saved = prefs(context)
        // Daily totals include activity before pairing, but only accept a new post-pairing
        // observation. The aggregate's start is legitimately earlier than sinceAt.
        if (reading.measuredAt < saved.getLong("sinceAt", 0) ||
            !LinkProtocol.shouldReplace(saved.getLong("stepsAt", 0).takeIf { it > 0 }, reading.measuredAt)) return false
        check(saved.edit().putLong("steps", reading.count).putLong("stepsStart", reading.startAt)
            .putLong("stepsAt", reading.measuredAt).putString("stepsZone", reading.zone).commit())
        return true
    }

    suspend fun sync(context: Context, urgent: Boolean = false) {
        val saved = prefs(context)
        val node = saved.getString("node", null) ?: return
        val session = saved.getString("session", null) ?: return
        if (!enabled(context)) return
        val request = PutDataMapRequest.create(LinkProtocol.SNAPSHOT).apply {
            dataMap.putInt("version", LinkProtocol.VERSION)
            dataMap.putString("session", session)
            dataMap.putString("phoneNode", node)
            dataMap.putString("device", "${Build.MANUFACTURER} ${Build.MODEL}".take(100))
            dataMap.putBoolean("automatic", CompanionStorage.automatic(context) && HeartMonitoring.hasBackgroundPermission(context))
            dataMap.putBoolean("stepsAutomatic", CompanionStorage.stepsAutomatic(context) && HeartMonitoring.hasStepsPermission(context))
            dataMap.putString("watchZone", ZoneId.systemDefault().id)
            // Updated status alone is NOT a new health measurement.
            dataMap.putLong("sentAt", System.currentTimeMillis())
            saved.getString("bpm", null)?.toDoubleOrNull()?.let {
                dataMap.putDouble("bpm", it)
                dataMap.putLong("measuredAt", saved.getLong("measuredAt", 0))
            }
            if (HeartMonitoring.hasStepsPermission(context) && saved.contains("steps")) {
                val reading = DailySteps.create(saved.getLong("steps", -1), saved.getLong("stepsStart", 0),
                    saved.getLong("stepsAt", 0), saved.getString("stepsZone", "") ?: "", System.currentTimeMillis())
                if (reading != null && reading.isToday(System.currentTimeMillis(), ZoneId.systemDefault().id)) {
                    dataMap.putLong("steps", reading.count)
                    dataMap.putLong("stepsStart", reading.startAt)
                    dataMap.putLong("stepsAt", reading.measuredAt)
                    dataMap.putString("stepsZone", reading.zone)
                }
            }
        }.asPutDataRequest()
        // Fresh passive batches also request prompt transport; the periodic worker is a fallback.
        if (urgent) request.setUrgent()
        Wearable.getDataClient(context).putDataItem(request).await()
        if (!matches(context, node, session) || !enabled(context)) deleteSnapshot(context)
    }

    fun matches(context: Context, node: String, session: String) = LinkProtocol.accepts(
        prefs(context).getString("node", null), prefs(context).getString("session", null), node, session)

    @Synchronized fun clear(context: Context) { check(prefs(context).edit().clear().commit()) }

    suspend fun deleteSnapshot(context: Context) {
        val ownNode = Wearable.getNodeClient(context).localNode.await()
        val uri = Uri.Builder().scheme("wear").authority(ownNode.id).path(LinkProtocol.SNAPSHOT).build()
        Wearable.getDataClient(context).deleteDataItems(uri).await()
    }
}

class PhoneControlListener : WearableListenerService() {
    override fun onMessageReceived(event: MessageEvent) {
        if (event.path !in setOf(LinkProtocol.START, LinkProtocol.STOP) || event.data.size > 1024) return
        runCatching {
            val message = JSONObject(String(event.data, Charsets.UTF_8))
            val session = message.getString("session")
            when (event.path) {
                LinkProtocol.START -> LocalPhoneLink.start(this, event.sourceNodeId, session, message.getLong("issuedAt"))
                LinkProtocol.STOP -> if (LocalPhoneLink.matches(this, event.sourceNodeId, session)) {
                    // Consent is removed before a new passive callback/worker can send anything.
                    LocalPhoneLink.clear(this)
                    CompanionStorage.setAutomatic(this, false)
                    CompanionStorage.setStepsAutomatic(this, false)
                    SyncWorker.cancel(this)
                    androidx.work.WorkManager.getInstance(this).enqueue(
                        androidx.work.OneTimeWorkRequestBuilder<StopMonitoringWorker>().build())
                }
            }
        }
    }
}

class StopMonitoringWorker(context: Context, params: androidx.work.WorkerParameters) : androidx.work.CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        // Do not stop a newly opted-in session racing an old disconnect.
        if (!LocalPhoneLink.enabled(applicationContext) && !CompanionStorage.automatic(applicationContext) &&
            !CompanionStorage.stepsAutomatic(applicationContext)) {
            runCatching { HeartMonitoring.disable(applicationContext) }
            runCatching { LocalPhoneLink.deleteSnapshot(applicationContext) }
        }
        return Result.success()
    }
}
