package com.jigyasa.extensions.railradar

import com.jigyasa.extensions.api.ExtensionFactory
import com.jigyasa.extensions.api.ExtensionError
import com.jigyasa.extensions.api.ExtensionResult
import com.jigyasa.extensions.api.ExtensionSource
import com.jigyasa.extensions.api.TransitRecord
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

class RailRadarFactory : ExtensionFactory {
    override fun create(): ExtensionSource = RailRadarSource()
}

/** Uses only RailRadar's documented REST endpoints; no site scraping. */
class RailRadarSource : ExtensionSource {
    override val id = BuildConfig.EXTENSION_ID
    override val name = BuildConfig.EXTENSION_NAME
    override val version = BuildConfig.EXTENSION_VERSION
    override val lang = "en"
    override val baseUrl = BuildConfig.EXTENSION_BASE_URL

    @Volatile private var apiKey: String? = null
    @Volatile private var configuredBaseUrl: String = baseUrl
    private val requestTimes = ArrayDeque<Long>()
    private val responseCache = mutableMapOf<String, Pair<Long, ExtensionResult<Any>>>()

    override suspend fun configure(values: Map<String, String>) {
        apiKey = values["apiKey"]?.trim()?.takeIf(String::isNotEmpty)
        val override = values["baseUrl"]?.trim()?.trimEnd('/')
        configuredBaseUrl = if (!override.isNullOrBlank() && override.startsWith("https://")) override else baseUrl
    }

    override suspend fun search(query: String): ExtensionResult<List<TransitRecord>> {
        if (apiKey.isNullOrBlank()) return missingKey()
        if (query.isBlank()) return ExtensionResult.Success(emptyList())
        val encoded = URLEncoder.encode(query.trim(), Charsets.UTF_8.name())
        val stationQuery = query.trim().matches(Regex("[A-Za-z]{2,6}"))
        val path = if (stationQuery) "/v1/lookup/search/stations?q=$encoded"
            else "/v1/lookup/search/trains?q=$encoded"
        return request(path).mapRecords(if (stationQuery) "station" else "train")
    }

    override suspend fun fetchDetails(id: String): ExtensionResult<TransitRecord> {
        if (apiKey.isNullOrBlank()) return missingKey()
        val (kind, value) = splitId(id)
        val encoded = pathEncode(value)
        val path = when (kind) {
            "station" -> "/v1/stations/$encoded/live"
            else -> "/v1/trains/$encoded/live"
        }
        return request(path).mapRecord(kind)
    }

    override suspend fun fetchItems(id: String): ExtensionResult<List<TransitRecord>> {
        if (apiKey.isNullOrBlank()) return missingKey()
        val (kind, value) = splitId(id)
        val encoded = pathEncode(value)
        val path = when (kind) {
            "station" -> "/v1/stations/$encoded/trains"
            else -> "/v1/trains/$encoded"
        }
        return request(path).mapRecords(if (kind == "station") "train" else "halt")
    }

    private suspend fun request(path: String): ExtensionResult<Any> = withContext(Dispatchers.IO) {
        val cacheKey = "${configuredBaseUrl.trimEnd('/')}$path:${apiKey?.hashCode()}"
        val now = System.currentTimeMillis()
        synchronized(responseCache) {
            responseCache[cacheKey]?.takeIf { now - it.first < 10_000 }?.let { return@withContext it.second }
        }
        if (!allowRequest(now)) {
            return@withContext ExtensionResult.Failure(
                ExtensionError("RATE_LIMIT", "RailRadar extension is limiting requests to protect the provider quota.", true),
            )
        }
        try {
            val connection = URL(configuredBaseUrl.trimEnd('/') + path).openConnection() as HttpURLConnection
            connection.requestMethod = "GET"
            connection.connectTimeout = 12_000
            connection.readTimeout = 12_000
            connection.setRequestProperty("Authorization", "Bearer ${apiKey.orEmpty()}")
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("User-Agent", "Voyager/0.1 (Android extension)")
            val status = connection.responseCode
            val stream = if (status in 200..299) connection.inputStream else connection.errorStream
            val body = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            connection.disconnect()
            val result: ExtensionResult<Any> = if (status !in 200..299) {
                ExtensionResult.Failure(ExtensionError("HTTP_$status", "RailRadar request failed ($status)", status == 429 || status >= 500))
            } else {
                val root = JSONObject(body)
                if (!root.optBoolean("success", true)) {
                    val error = root.optJSONObject("error")
                    ExtensionResult.Failure(ExtensionError(error?.optString("code", "API_ERROR") ?: "API_ERROR", error?.optString("message", "RailRadar returned an error") ?: "RailRadar returned an error", false))
                } else {
                    ExtensionResult.Success(root.opt("data") ?: root)
                }
            }
            if (result is ExtensionResult.Success) synchronized(responseCache) {
                responseCache[cacheKey] = now to result
            }
            result
        } catch (error: Exception) {
            ExtensionResult.Failure(ExtensionError("NETWORK", error.message ?: "RailRadar is unavailable", true))
        }
    }

    private fun allowRequest(now: Long): Boolean = synchronized(requestTimes) {
        while (requestTimes.isNotEmpty() && now - requestTimes.first() >= 60_000) requestTimes.removeFirst()
        if (requestTimes.size >= 25) return@synchronized false
        requestTimes.addLast(now)
        true
    }

    private fun ExtensionResult<Any>.mapRecords(kind: String): ExtensionResult<List<TransitRecord>> = when (this) {
        is ExtensionResult.Failure -> this
        is ExtensionResult.Success -> ExtensionResult.Success(toRecords(value, kind), cached)
    }

    private fun ExtensionResult<Any>.mapRecord(kind: String): ExtensionResult<TransitRecord> = when (this) {
        is ExtensionResult.Failure -> this
        is ExtensionResult.Success -> ExtensionResult.Success(toRecord(value, kind), cached)
    }

    private fun toRecords(value: Any, kind: String): List<TransitRecord> {
        val array = when (value) {
            is JSONArray -> value
            is JSONObject -> sequenceOf("results", "trains", "stations", "items", "halts", "data")
                .mapNotNull { value.optJSONArray(it) }.firstOrNull()
            else -> null
        } ?: return listOf(toRecord(value, kind))
        return (0 until array.length()).mapNotNull { index ->
            array.optJSONObject(index)?.let { toRecord(it, kind) }
        }
    }

    private fun toRecord(value: Any, defaultKind: String): TransitRecord {
        val json = value as? JSONObject ?: JSONObject().put("value", value.toString())
        val number = json.optString("trainNumber", json.optString("number", json.optString("code", json.optString("id", "unknown"))))
        val title = json.optString("trainName", json.optString("name", json.optString("stationName", number)))
        val subtitle = json.optString("status", json.optString("stationCode", json.optString("delayMinutes", ""))).ifBlank { null }
        val position = json.optJSONObject("currentLocation") ?: json.optJSONObject("location")
        val records = mutableMapOf<String, String>()
        json.keys().forEach { key ->
            val item = json.opt(key)
            if (item != null && item !is JSONObject && item !is JSONArray) records[key] = item.toString()
        }
        return TransitRecord(
            id = "$defaultKind:$number",
            kind = defaultKind,
            title = title,
            subtitle = subtitle,
            latitude = position?.takeIf { it.has("latitude") }?.optDouble("latitude"),
            longitude = position?.takeIf { it.has("longitude") }?.optDouble("longitude"),
            attributes = records,
            payloadJson = json.toString(),
        )
    }

    private fun splitId(id: String): Pair<String, String> {
        val index = id.indexOf(':')
        return if (index > 0) id.substring(0, index) to id.substring(index + 1)
            else "train" to id
    }

    private fun pathEncode(value: String) = URLEncoder.encode(value, Charsets.UTF_8.name()).replace("+", "%20")

    private fun missingKey() = ExtensionResult.Failure(
        ExtensionError("CONFIG_REQUIRED", "Add a RailRadar API key in the extension settings.")
    )
}
