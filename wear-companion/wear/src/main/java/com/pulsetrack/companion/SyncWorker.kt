package com.pulsetrack.companion

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.time.Instant
import java.util.concurrent.TimeUnit

class SyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        if (LocalPhoneLink.enabled(applicationContext)) {
            return@withContext try { LocalPhoneLink.sync(applicationContext, inputData.getBoolean("urgent", false)); Result.success() }
            catch (_: Exception) { Result.retry() }
        }
        val session = CompanionStorage.session(applicationContext) ?: return@withContext Result.success()
        if (CompanionStorage.isRevoked(applicationContext)) return@withContext Result.success()
        if (runCatching { Instant.parse(session.expiresAt).isBefore(Instant.now()) }.getOrDefault(true)) {
            CompanionStorage.revoke(applicationContext, session.sessionId)
            return@withContext Result.success()
        }
        val samples = CompanionStorage.pending(applicationContext)
        if (samples.length() == 0) return@withContext Result.success()
        try {
            CompanionApi.request("/sessions/${session.sessionId}/samples", JSONObject().put("samples", samples), session.writeToken)
            val ids = (0 until samples.length()).map { samples.getJSONObject(it).getString("id") }.toSet()
            CompanionStorage.acknowledge(applicationContext, session.sessionId, ids)
            Result.success()
        } catch (_: ConnectionExpired) {
            CompanionStorage.revoke(applicationContext, session.sessionId)
            Result.success()
        } catch (_: Exception) { Result.retry() }
    }

    companion object {
        private fun constraints(context: Context) = Constraints.Builder().apply {
            // Data Layer can use the watch/phone link without an internet connection.
            if (!LocalPhoneLink.enabled(context)) setRequiredNetworkType(NetworkType.CONNECTED)
        }.build()

        fun schedule(context: Context) {
            WorkManager.getInstance(context).enqueueUniquePeriodicWork("companion-periodic", ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<SyncWorker>(15, TimeUnit.MINUTES).setConstraints(constraints(context))
                    .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS).build())
        }

        fun flush(context: Context) {
            WorkManager.getInstance(context).enqueueUniqueWork("companion-upload", ExistingWorkPolicy.APPEND_OR_REPLACE,
                OneTimeWorkRequestBuilder<SyncWorker>().setConstraints(constraints(context))
                    .setInputData(androidx.work.workDataOf("urgent" to true))
                    .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS).build())
        }

        fun cancel(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork("companion-periodic")
            WorkManager.getInstance(context).cancelUniqueWork("companion-upload")
        }
    }
}
