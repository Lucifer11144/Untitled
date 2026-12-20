package com.jigyasa.extensions.reclaimbuses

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

class ReclaimBusesFactory : ExtensionFactory {
    override fun create(): ExtensionSource = ReclaimBusesSource()
}

/** Uses Reclaim City's documented transit API. Does not scrape the web map. */
class ReclaimBusesSource : ExtensionSource {
    override val id = BuildConfig.EXTENSION_ID
    override val name = BuildConfig.EXTENSION_NAME
    override val version = BuildConfig.EXTENSION_VERSION
    override val lang = "en"
    override val baseUrl = BuildConfig.EXTENSION_BASE_URL

    @Volatile private var system = "mtc"
    @Volatile private var configuredBaseUrl: String = baseUrl
    private val requestTimes = ArrayDeque<Long>()
    private val responseCache = mutableMapOf<String, Pair<Long, ExtensionResult<Any>>>()

    override suspend fun configure(values: Map<String, String>) {
        // Extension settings can select another documented Reclaim system.
        system = values["system"]?.trim()?.takeIf(String::isNotEmpty) ?: "mtc"
        val override = values["baseUrl"]?.trim()?.trimEnd('/')
        configuredBaseUrl = if (!override.isNullOrBlank() && override.startsWith("https://")) override else baseUrl
    }

    override suspend fun search(query: String): ExtensionResult<List<TransitRecord>> {
        if (query.isBlank()) return ExtensionResult.Success(emptyList())
        val encoded = encode(query.trim())
        val path = if (query.trim().matches(Regex("[A-Za-z0-9 -]{1,12}"))) {
            "/transit/v1/route?system=${encode(system)}&route=$encoded"
        } else {
            "/transit/v1/stops?system=${encode(system)}&q=$encoded&limit=20"
        }
        val kind = if (path.contains("/route?")) "route" else "stop"
        return request(path).mapRecords(kind)
    }

    override suspend fun fetchDetails(id: String): ExtensionResult<TransitRecord> {
        val (kind, value) = splitId(id)
        val path = when (kind) {
            "route" -> "/transit/v1/route?system=${encode(system)}&route=${encode(value)}"
            else -> "/transit/v1/departures?system=${encode(system)}&stop=${encode(value)}&window_min=120"
        }
        return request(path).mapRecord(kind)
    }

    override suspend fun fetchItems(id: String): ExtensionResult<List<TransitRecord>> {
        val (kind, value) = splitId(id)
        val path = when (kind) {
            "route" -> "/transit/v1/buses?system=${encode(system)}&route=${encode(value)}&limit=100"
            else -> "/transit/v1/departures?system=${encode(system)}&stop=${encode(value)}&window_min=120&limit=80"
        }
        return request(path).mapRecords(if (kind == "route") "vehicle" else "departure")
    }

    private suspend fun request(path: String): ExtensionResult<Any> = withContext(Dispatchers.IO) {
        val cacheKey = "${configuredBaseUrl.trimEnd('/')}$path"
        val now = System.currentTimeMillis()
        synchronized(responseCache) {
            responseCache[cacheKey]?.takeIf { now - it.first < 15_000 }?.let { return@withContext it.second }
        }
        if (!allowRequest(now)) {
            return@withContext ExtensionResult.Failure(
                ExtensionError("RATE_LIMIT", "Reclaim extension is limiting requests to respect the public API quota.", true),
            )
        }
        try {
            val connection = URL(configuredBaseUrl.trimEnd('/') + path).openConnection() as HttpURLConnection
            connection.requestMethod = "GET"
            connection.connectTimeout = 12_000
            connection.readTimeout = 12_000
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("User-Agent", "Voyager/0.1 (+https://github.com/Lucifer11144/Untitled)")
            val status = connection.responseCode
            val body = (if (status in 200..299) connection.inputStream else connection.errorStream)
                ?.bufferedReader()?.use { it.readText() }.orEmpty()
            connection.disconnect()
            val result: ExtensionResult<Any> = if (status !in 200..299) {
                ExtensionResult.Failure(ExtensionError("HTTP_$status", "Reclaim transit request failed ($status)", status == 429 || status >= 500))
            } else {
                ExtensionResult.Success(JSONObject(body))
            }
            if (result is ExtensionResult.Success) synchronized(responseCache) {
                responseCache[cacheKey] = now to result
            }
            result
        } catch (error: Exception) {
            ExtensionResult.Failure(ExtensionError("NETWORK", error.message ?: "Reclaim transit is unavailable", true))
        }
    }

    private fun allowRequest(now: Long): Boolean = synchronized(requestTimes) {
        while (requestTimes.isNotEmpty() && now - requestTimes.first() >= 60_000) requestTimes.removeFirst()
        if (requestTimes.size >= 100) return@synchronized false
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
        val objectValue = value as? JSONObject ?: return listOf(toRecord(value, kind))
        val array = sequenceOf("results", "stops", "routes", "departures", "buses", "vehicles", "items")
            .mapNotNull { objectValue.optJSONArray(it) }
            .firstOrNull()
            ?: objectValue.optJSONObject("data")?.let { nested ->
                sequenceOf("results", "stops", "routes", "departures", "buses", "vehicles", "items")
                    .mapNotNull { nested.optJSONArray(it) }.firstOrNull()
            }
            ?: return listOf(toRecord(objectValue, kind))
        return (0 until array.length()).mapNotNull { i ->
            val row = array.optJSONObject(i) ?: return@mapNotNull null
            toRecord(row, kind)
        }
    }

    private fun toRecord(value: Any, kind: String): TransitRecord {
        val json = value as? JSONObject ?: JSONObject().put("value", value.toString())
        val id = json.optString("id", json.optString("route_id", json.optString("stop_id", json.optString("vehicle_id", "unknown"))))
        val title = json.optString("name", json.optString("route_short_name", json.optString("route_number", json.optString("stop_name", id))))
        val subtitle = json.optString("description", json.optString("agency", json.optString("arrival", ""))).ifBlank { null }
        val records = mutableMapOf<String, String>()
        json.keys().forEach { key ->
            val item = json.opt(key)
            if (item != null && item !is JSONObject && item !is JSONArray) records[key] = item.toString()
        }
        val latitude = if (json.has("lat")) json.optDouble("lat") else if (json.has("latitude")) json.optDouble("latitude") else null
        val longitude = if (json.has("lon")) json.optDouble("lon") else if (json.has("lng")) json.optDouble("lng") else if (json.has("longitude")) json.optDouble("longitude") else null
        return TransitRecord(
            id = "$kind:$id",
            kind = kind,
            title = title,
            subtitle = subtitle,
            latitude = latitude,
            longitude = longitude,
            attributes = records,
            payloadJson = json.toString(),
        )
    }

    private fun splitId(id: String): Pair<String, String> {
        val index = id.indexOf(':')
        return if (index > 0) id.substring(0, index) to id.substring(index + 1)
            else "stop" to id
    }

    private fun encode(value: String) = URLEncoder.encode(value, Charsets.UTF_8.name())
}
