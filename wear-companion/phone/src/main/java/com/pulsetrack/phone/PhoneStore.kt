package com.pulsetrack.phone

import android.content.Context
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataItem
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import com.pulsetrack.link.LinkProtocol
import com.pulsetrack.link.DailySteps
import com.pulsetrack.link.WatchBrand
import kotlinx.coroutines.tasks.await
import org.json.JSONObject
import java.util.UUID
import java.time.ZoneId

/** One selected source. Never add daily totals from multiple watches or phone sources. */
object PhoneStore {
    fun prefs(context: Context) = context.getSharedPreferences("phone-health", Context.MODE_PRIVATE)
    fun brand(context: Context) = runCatching { WatchBrand.valueOf(prefs(context).getString("brand", "SAMSUNG")!!) }.getOrDefault(WatchBrand.SAMSUNG)
    fun session(context: Context) = prefs(context).getString("session", null)
    fun route(context: Context) = prefs(context).getString("route", null)
    fun node(context: Context) = prefs(context).getString("node", null)
    fun snapshot(context: Context): JSONObject? = runCatching { JSONObject(prefs(context).getString("snapshot", "")!!) }.getOrNull()
    fun watchSteps(snapshot: JSONObject, now: Long = System.currentTimeMillis()): DailySteps? =
        if (!snapshot.has("steps") || !snapshot.has("stepsStart")) null else DailySteps.create(
            snapshot.optLong("steps", -1), snapshot.optLong("stepsStart"), snapshot.optLong("stepsAt"),
            snapshot.optString("stepsZone"), now)

    @Synchronized fun select(context: Context, brand: WatchBrand) {
        check(prefs(context).edit().clear().putString("brand", brand.name).commit())
    }
    @Synchronized fun begin(context: Context, route: String, node: String? = null): String {
        val session = UUID.randomUUID().toString()
        check(prefs(context).edit().putString("session", session).putString("route", route)
            .putString("node", node).remove("snapshot").commit())
        return session
    }
    @Synchronized fun clear(context: Context) { select(context, brand(context)) }

    @Synchronized fun acceptWatch(context: Context, item: DataItem) {
        if (route(context) != "wear" || item.uri.path != LinkProtocol.SNAPSHOT || (item.data?.size ?: 0) > 8192) return
        runCatching {
            val map = DataMapItem.fromDataItem(item).dataMap
            if (map.getInt("version") != LinkProtocol.VERSION || !LinkProtocol.accepts(
                node(context), session(context), item.uri.host ?: "", map.getString("session") ?: "")) return
            val previous = snapshot(context)
            val next = previous ?: JSONObject()
            next.put("device", map.getString("device")?.take(100)).put("receivedAt", System.currentTimeMillis())
                .put("automatic", map.getBoolean("automatic"))
                .put("stepsAutomatic", map.getBoolean("stepsAutomatic"))
            runCatching { map.getString("watchZone")?.let { ZoneId.of(it).id } }.getOrNull()?.let { next.put("watchZone", it) }
            val time = map.getLong("measuredAt")
            val bpm = map.getDouble("bpm", Double.NaN)
            if (LinkProtocol.validHeartRate(bpm, time, System.currentTimeMillis()) &&
                LinkProtocol.shouldReplace(previous?.optLong("heartAt")?.takeIf { it > 0 }, time)) {
                next.put("heartRate", bpm).put("heartAt", time)
            }
            val steps = runCatching {
                if (listOf("steps", "stepsStart", "stepsAt", "stepsZone").all { map.containsKey(it) }) {
                    DailySteps.create(map.getLong("steps"), map.getLong("stepsStart"), map.getLong("stepsAt"),
                        map.getString("stepsZone") ?: "", System.currentTimeMillis())
                } else null
            }.getOrNull()
            if (steps != null && LinkProtocol.shouldReplace(previous?.optLong("stepsAt")?.takeIf { it > 0 }, steps.measuredAt)) {
                next.put("steps", steps.count).put("stepsStart", steps.startAt).put("stepsAt", steps.measuredAt)
                    .put("stepsZone", steps.zone).put("stepsDay", steps.day)
            }
            check(prefs(context).edit().putString("snapshot", next.toString()).commit())
        }
    }
    @Synchronized fun acceptHealth(context: Context, session: String, brand: WatchBrand, snapshot: JSONObject) {
        if (route(context) != "health" || session(context) != session || brand(context) != brand) return
        check(prefs(context).edit().putString("snapshot", snapshot.toString()).commit())
    }
}

object WatchLink {
    suspend fun start(context: Context) {
        val node = PhoneStore.node(context) ?: return
        val session = PhoneStore.session(context) ?: return
        val payload = JSONObject().put("session", session).put("issuedAt", System.currentTimeMillis()).toString().toByteArray()
        Wearable.getMessageClient(context).sendMessage(node, LinkProtocol.START, payload).await()
        // Also recover a persisted latest item after a foreground reopen/process restart.
        val buffer = Wearable.getDataClient(context).dataItems.await()
        try { buffer.forEach { PhoneStore.acceptWatch(context, it) } } finally { buffer.release() }
    }
    suspend fun stop(context: Context, node: String, session: String) {
        val payload = JSONObject().put("session", session).toString().toByteArray()
        Wearable.getMessageClient(context).sendMessage(node, LinkProtocol.STOP, payload).await()
    }
}

class WatchDataListener : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        events.forEach { if (it.type == DataEvent.TYPE_CHANGED) PhoneStore.acceptWatch(this, it.dataItem) }
    }
}
