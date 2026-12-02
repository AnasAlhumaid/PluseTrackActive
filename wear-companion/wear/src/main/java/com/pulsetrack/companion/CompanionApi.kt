package com.pulsetrack.companion

import org.json.JSONObject
import java.net.URL
import javax.net.ssl.HttpsURLConnection

class ConnectionExpired : Exception()

object CompanionApi {
    fun request(path: String, payload: JSONObject, token: String? = null): JSONObject? {
        check(BuildConfig.API_BASE_URL.startsWith("https://"))
        val connection = URL(BuildConfig.API_BASE_URL.trimEnd('/') + path).openConnection() as HttpsURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = 15000
            connection.readTimeout = 15000
            connection.instanceFollowRedirects = false
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setRequestProperty("Accept", "application/json")
            token?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
            connection.outputStream.use { it.write(payload.toString().toByteArray(Charsets.UTF_8)) }
            val status = connection.responseCode
            if (status == 401 || status == 410) throw ConnectionExpired()
            check(status in 200..299)
            if (status == 204) return null
            return connection.inputStream.bufferedReader().use { JSONObject(it.readText()) }
        } finally { connection.disconnect() }
    }
}
