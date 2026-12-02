package com.pulsetrack.companion

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import androidx.health.services.client.HealthServices
import androidx.health.services.client.PassiveListenerService
import androidx.health.services.client.data.DataPointContainer
import androidx.health.services.client.data.DataType
import androidx.health.services.client.data.PassiveListenerConfig
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.guava.await
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Instant
import java.time.ZoneId

object HeartMonitoring {
    private val registration = Mutex()
    fun hasBackgroundPermission(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.BODY_SENSORS) == PackageManager.PERMISSION_GRANTED &&
            (Build.VERSION.SDK_INT < 33 || context.checkSelfPermission(Manifest.permission.BODY_SENSORS_BACKGROUND) == PackageManager.PERMISSION_GRANTED)

    fun hasStepsPermission(context: Context) =
        context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    private fun hasRoute(context: Context) = LocalPhoneLink.enabled(context) ||
        (CompanionStorage.session(context) != null && !CompanionStorage.isRevoked(context))

    suspend fun enable(context: Context) = registration.withLock {
        check(hasBackgroundPermission(context))
        register(context, heart = true, steps = CompanionStorage.stepsAutomatic(context) &&
            hasStepsPermission(context) && LocalPhoneLink.bound(context))
    }

    suspend fun enableSteps(context: Context) = registration.withLock {
        check(LocalPhoneLink.bound(context) && hasStepsPermission(context))
        register(context, heart = CompanionStorage.automatic(context) && hasBackgroundPermission(context), steps = true)
    }

    suspend fun restore(context: Context) = registration.withLock {
        register(context, heart = CompanionStorage.automatic(context) && hasBackgroundPermission(context),
            steps = CompanionStorage.stepsAutomatic(context) && hasStepsPermission(context) && LocalPhoneLink.bound(context))
    }

    private suspend fun register(context: Context, heart: Boolean, steps: Boolean) {
        check(hasRoute(context))
        val client = HealthServices.getClient(context).passiveMonitoringClient
        if (!heart && !steps) {
            CompanionStorage.setAutomatic(context, false)
            CompanionStorage.setStepsAutomatic(context, false)
            client.clearPassiveListenerServiceAsync().await()
            if (LocalPhoneLink.bound(context)) SyncWorker.flush(context)
            return
        }
        val capabilities = client.getCapabilitiesAsync().await()
        val types = mutableSetOf<DataType<*, *>>()
        if (heart) { check(DataType.HEART_RATE_BPM in capabilities.supportedDataTypesPassiveMonitoring); types.add(DataType.HEART_RATE_BPM) }
        if (steps) { check(DataType.STEPS_DAILY in capabilities.supportedDataTypesPassiveMonitoring); types.add(DataType.STEPS_DAILY) }
        client.setPassiveListenerServiceAsync(HeartRateListener::class.java,
            PassiveListenerConfig.builder().setDataTypes(types).build()).await()
        // A disconnect may have happened while registration was in flight.
        if (!hasRoute(context)) {
            client.clearPassiveListenerServiceAsync().await()
            error("Sharing was stopped")
        }
        CompanionStorage.setAutomatic(context, heart)
        CompanionStorage.setStepsAutomatic(context, steps)
        SyncWorker.schedule(context)
        if (LocalPhoneLink.bound(context)) SyncWorker.flush(context)
    }

    suspend fun disable(context: Context) = registration.withLock {
        CompanionStorage.setAutomatic(context, false)
        CompanionStorage.setStepsAutomatic(context, false)
        try { HealthServices.getClient(context).passiveMonitoringClient.clearPassiveListenerServiceAsync().await() }
        finally { if (LocalPhoneLink.bound(context)) SyncWorker.flush(context) }
    }
}

class HeartRateListener : PassiveListenerService() {
    override fun onNewDataPointsReceived(dataPoints: DataPointContainer) {
        val boot = Instant.ofEpochMilli(System.currentTimeMillis() - SystemClock.elapsedRealtime())
        var receivedNewReading = false
        if (CompanionStorage.automatic(this) && HeartMonitoring.hasBackgroundPermission(this)) {
            for (point in dataPoints.getData(DataType.HEART_RATE_BPM)) {
                if (CompanionStorage.enqueue(this, point.value, boot.plus(point.timeDurationFromBoot))) receivedNewReading = true
            }
        }
        if (CompanionStorage.stepsAutomatic(this) && HeartMonitoring.hasStepsPermission(this) && LocalPhoneLink.bound(this)) {
            val zone = ZoneId.systemDefault().id
            for (point in dataPoints.getData(DataType.STEPS_DAILY)) {
                if (LocalPhoneLink.recordSteps(this, point.value, point.getStartInstant(boot).toEpochMilli(),
                        point.getEndInstant(boot).toEpochMilli(), zone)) receivedNewReading = true
            }
        }
        // One transfer for the accepted batch, not one per heartbeat. Don't add another
        // 15-minute periodic delay after Health Services has already batched the sensor data.
        if (receivedNewReading && LocalPhoneLink.bound(this)) SyncWorker.flush(this)
    }

    override fun onPermissionLost() {
        if (!HeartMonitoring.hasBackgroundPermission(this)) CompanionStorage.setAutomatic(this, false)
        if (!HeartMonitoring.hasStepsPermission(this)) CompanionStorage.setStepsAutomatic(this, false)
        // Health Services can remove the whole registration when one permission is lost.
        // Restore only the remaining explicitly enabled/permitted metrics.
        if (CompanionStorage.automatic(this) || CompanionStorage.stepsAutomatic(this)) {
            WorkManager.getInstance(this).enqueueUniqueWork("companion-restore", ExistingWorkPolicy.KEEP,
                OneTimeWorkRequestBuilder<RestoreMonitoringWorker>().build())
        }
        if (LocalPhoneLink.bound(this)) SyncWorker.flush(this)
    }
}

class RestoreMonitoringWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val hasRoute = LocalPhoneLink.enabled(applicationContext) ||
            (CompanionStorage.session(applicationContext) != null && !CompanionStorage.isRevoked(applicationContext))
        if ((!CompanionStorage.automatic(applicationContext) && !CompanionStorage.stepsAutomatic(applicationContext)) ||
            !hasRoute) return Result.success()
        return try { HeartMonitoring.restore(applicationContext); Result.success() } catch (_: Exception) { Result.retry() }
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)) return
        WorkManager.getInstance(context).enqueueUniqueWork("companion-restore", ExistingWorkPolicy.KEEP,
            OneTimeWorkRequestBuilder<RestoreMonitoringWorker>().build())
    }
}
