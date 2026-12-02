package com.pulsetrack.companion

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import java.time.Instant
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class WatchSession(val sessionId: String, val writeToken: String, val expiresAt: String)

/** Tokens are encrypted with a non-exportable Android Keystore key; backup is disabled. */
object CompanionStorage {
    private const val KEY_ALIAS = "pulsetrack-companion-session"
    private fun prefs(context: Context) = context.getSharedPreferences("companion", Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }

    @Synchronized fun session(context: Context): WatchSession? {
        val saved = prefs(context).getString("session", null) ?: return null
        return runCatching {
            val parts = saved.split(":")
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)))
            val json = JSONObject(String(cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP)), Charsets.UTF_8))
            WatchSession(json.getString("sessionId"), json.getString("writeToken"), json.getString("expiresAt"))
        }.getOrNull()
    }

    @Synchronized fun save(context: Context, session: WatchSession) {
        val json = JSONObject().put("sessionId", session.sessionId).put("writeToken", session.writeToken).put("expiresAt", session.expiresAt)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val ciphertext = cipher.doFinal(json.toString().toByteArray(Charsets.UTF_8))
        val encrypted = Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + ":" + Base64.encodeToString(ciphertext, Base64.NO_WRAP)
        check(prefs(context).edit().putString("session", encrypted).remove("queue").putBoolean("revoked", false).commit())
    }

    @Synchronized fun forget(context: Context) {
        check(prefs(context).edit().clear().commit())
    }

    fun isRevoked(context: Context) = prefs(context).getBoolean("revoked", false)
    @Synchronized fun revoke(context: Context, sessionId: String) {
        if (session(context)?.sessionId == sessionId) prefs(context).edit().putBoolean("revoked", true).apply()
    }
    fun automatic(context: Context) = prefs(context).getBoolean("automatic", false)
    fun setAutomatic(context: Context, enabled: Boolean) { prefs(context).edit().putBoolean("automatic", enabled).apply() }
    fun stepsAutomatic(context: Context) = prefs(context).getBoolean("stepsAutomatic", false)
    fun setStepsAutomatic(context: Context, enabled: Boolean) { prefs(context).edit().putBoolean("stepsAutomatic", enabled).apply() }

    @Synchronized fun enqueue(context: Context, bpm: Double, measuredAt: Instant): Boolean {
        if (LocalPhoneLink.enabled(context)) {
            return LocalPhoneLink.record(context, bpm, measuredAt)
        }
        if (!bpm.isFinite() || bpm !in 20.0..250.0 || session(context) == null || isRevoked(context)) return false
        val queue = pending(context)
        // Bound storage and upload cost; only the newest 120 readings are needed for this pilot.
        val updated = JSONArray()
        for (i in maxOf(0, queue.length() - 119) until queue.length()) updated.put(queue.getJSONObject(i))
        updated.put(JSONObject().put("id", UUID.randomUUID().toString())
            .put("metric", "heartRate").put("unit", "bpm").put("value", bpm)
            .put("measuredAt", measuredAt.toString()))
        check(prefs(context).edit().putString("queue", updated.toString()).commit())
        return true
    }

    @Synchronized fun pending(context: Context): JSONArray {
        val queue = runCatching { JSONArray(prefs(context).getString("queue", "[]")) }.getOrElse { JSONArray() }
        val valid = JSONArray()
        val oldest = Instant.now().minusSeconds(6 * 86400)
        for (i in 0 until queue.length()) {
            val sample = queue.optJSONObject(i) ?: continue
            val date = runCatching { Instant.parse(sample.getString("measuredAt")) }.getOrNull() ?: continue
            if (date.isAfter(oldest)) valid.put(sample)
        }
        return valid
    }

    @Synchronized fun acknowledge(context: Context, sessionId: String, ids: Set<String>) {
        if (session(context)?.sessionId != sessionId) return
        val remaining = JSONArray()
        val queue = pending(context)
        for (i in 0 until queue.length()) {
            val sample = queue.getJSONObject(i)
            if (sample.getString("id") !in ids) remaining.put(sample)
        }
        check(prefs(context).edit().putString("queue", remaining.toString()).commit())
    }
}
