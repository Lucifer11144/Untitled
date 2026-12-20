package com.jigyasa.extensions.api

/**
 * Stable host/extension boundary for Voyager (com.jigyasa.app).
 *
 * The app loads extension APKs into its own process and checks the package,
 * version, APK SHA-256, signer SHA-256 and the `com.jigyasa.extension.*`
 * manifest metadata before resolving [ExtensionFactory]. Extensions are
 * trusted code, not a sandbox. Keep this contract source-compatible with the
 * host copy in android/extension-api.
 */
interface ExtensionSource {
    val id: String
    val name: String
    val version: String
    val lang: String
    val baseUrl: String

    suspend fun configure(values: Map<String, String>) = Unit
    suspend fun search(query: String): ExtensionResult<List<TransitRecord>>
    suspend fun fetchDetails(id: String): ExtensionResult<TransitRecord>
    suspend fun fetchItems(id: String): ExtensionResult<List<TransitRecord>>
}

interface ExtensionFactory {
    fun create(): ExtensionSource
}

sealed class ExtensionResult<out T> {
    data class Success<T>(val value: T, val cached: Boolean = false) : ExtensionResult<T>()
    data class Failure(val error: ExtensionError) : ExtensionResult<Nothing>()
}

data class ExtensionError(
    val code: String,
    val message: String,
    val retryable: Boolean = false,
)

data class TransitRecord(
    val id: String,
    val kind: String,
    val title: String,
    val subtitle: String? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val updatedAtEpochSeconds: Long? = null,
    val attributes: Map<String, String> = emptyMap(),
    val payloadJson: String? = null,
)
