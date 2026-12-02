package com.pulsetrack.phone

import android.content.Context
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.HealthConnectFeatures
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.*
import androidx.health.connect.client.records.metadata.DataOrigin
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.work.*
import com.pulsetrack.link.WatchBrand
import org.json.JSONObject
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.concurrent.TimeUnit

/** Conditional vendor import, not a replacement for Mi Fitness/Zepp's watch synchronization. */
class HealthImport(private val context: Context) {
    companion object {
        val permissions = setOf(
            HealthPermission.getReadPermission(StepsRecord::class),
            HealthPermission.getReadPermission(HeartRateRecord::class),
            HealthPermission.getReadPermission(SleepSessionRecord::class),
            HealthPermission.getReadPermission(ExerciseSessionRecord::class))
        const val BACKGROUND = HealthPermission.PERMISSION_READ_HEALTH_DATA_IN_BACKGROUND
    }
    fun available() = HealthConnectClient.getSdkStatus(context) == HealthConnectClient.SDK_AVAILABLE
    private val client by lazy { HealthConnectClient.getOrCreate(context) }
    fun supportsBackground() = available() && client.features.getFeatureStatus(
        HealthConnectFeatures.FEATURE_READ_HEALTH_DATA_IN_BACKGROUND) == HealthConnectFeatures.FEATURE_STATUS_AVAILABLE
    suspend fun granted() = if (available()) client.permissionController.getGrantedPermissions() else emptySet()

    suspend fun refresh(background: Boolean = false) {
        if (!available() || PhoneStore.route(context) != "health") return
        val session = PhoneStore.session(context) ?: return
        val brand = PhoneStore.brand(context)
        val granted = granted()
        if (background && (BACKGROUND !in granted || !supportsBackground())) return
        val origin = setOf(DataOrigin(brand.origin))
        val now = Instant.now()
        val week = TimeRangeFilter.between(now.minusSeconds(7 * 86400), now)
        val snapshot = JSONObject().put("origin", brand.origin).put("receivedAt", now.toEpochMilli())
            .put("background", BACKGROUND in granted && supportsBackground())
        if (HealthPermission.getReadPermission(StepsRecord::class) in granted) {
            val midnight = LocalDate.now().atStartOfDay(ZoneId.systemDefault()).toInstant()
            val sum = client.aggregate(AggregateRequest(setOf(StepsRecord.COUNT_TOTAL),
                TimeRangeFilter.between(midnight, now), origin))[StepsRecord.COUNT_TOTAL]
            sum?.let { snapshot.put("steps", it).put("stepsDay", LocalDate.now().toString()) }
        }
        if (HealthPermission.getReadPermission(HeartRateRecord::class) in granted) {
            val records = client.readRecords(ReadRecordsRequest(HeartRateRecord::class, week, origin,
                ascendingOrder = false, pageSize = 100)).records
            records.flatMap { it.samples }.maxByOrNull { it.time }?.let {
                snapshot.put("heartRate", it.beatsPerMinute).put("heartAt", it.time.toEpochMilli())
            }
        }
        if (HealthPermission.getReadPermission(SleepSessionRecord::class) in granted) {
            client.readRecords(ReadRecordsRequest(SleepSessionRecord::class, week, origin,
                ascendingOrder = false, pageSize = 1)).records.firstOrNull()?.let {
                // This is a session window, not computed time asleep or Samsung's sleep score.
                snapshot.put("sleepMinutes", Duration.between(it.startTime, it.endTime).toMinutes())
                    .put("sleepAt", it.endTime.toEpochMilli())
            }
        }
        if (HealthPermission.getReadPermission(ExerciseSessionRecord::class) in granted) {
            val records = client.readRecords(ReadRecordsRequest(ExerciseSessionRecord::class, week, origin,
                ascendingOrder = false, pageSize = 1)).records
            records.firstOrNull()?.let {
                snapshot.put("exerciseMinutes", Duration.between(it.startTime, it.endTime).toMinutes())
                    .put("exerciseAt", it.endTime.toEpochMilli())
            }
        }
        // Rebuild rather than merge, so revocations/deletions cannot leave stale cached metrics.
        PhoneStore.acceptHealth(context, session, brand, snapshot)
    }
}

class HealthImportWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = try {
        HealthImport(applicationContext).refresh(background = true)
        Result.success()
    } catch (_: SecurityException) { Result.success() }
      catch (_: Exception) { Result.retry() }

    companion object {
        fun schedule(context: Context) {
            WorkManager.getInstance(context).enqueueUniquePeriodicWork("health-import", ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<HealthImportWorker>(15, TimeUnit.MINUTES).build())
        }
        fun cancel(context: Context) { WorkManager.getInstance(context).cancelUniqueWork("health-import") }
    }
}
