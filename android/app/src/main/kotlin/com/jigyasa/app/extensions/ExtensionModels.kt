package com.jigyasa.app.extensions

import com.jigyasa.extensions.api.TransitRecord

internal data class ExtensionRepository(
    val url: String,
    val signerSha256: String,
    val bundled: Boolean = false,
)

internal data class ExtensionManifestEntry(
    val name: String,
    val pkg: String,
    val id: String,
    val version: String,
    val versionCode: Long,
    val apkUrl: String,
    val sha256: String,
    val signerSha256: String,
    val factoryClass: String,
    val repositoryUrl: String,
    val provider: String = "",
    val description: String = "",
    val homepage: String = "",
    val apiBaseUrl: String = "",
)

internal data class InstalledExtension(
    val id: String,
    val name: String,
    val pkg: String,
    val version: String,
    val versionCode: Long,
    val apkPath: String,
    val sha256: String,
    val signerSha256: String,
    val repositoryUrl: String,
    val provider: String = "",
    val description: String = "",
    val homepage: String = "",
    val apiBaseUrl: String = "",
)

internal data class LoadedExtension(
    val metadata: InstalledExtension,
    val source: com.jigyasa.extensions.api.ExtensionSource,
)

internal data class ExtensionSnapshot(
    val repositories: List<ExtensionRepository> = emptyList(),
    val available: List<ExtensionManifestEntry> = emptyList(),
    val installed: List<InstalledExtension> = emptyList(),
    val loaded: List<InstalledExtension> = emptyList(),
    val downloading: String? = null,
    val downloadProgress: Int? = null,
    val error: String? = null,
)

internal fun TransitRecord.toMap(): Map<String, Any?> = mapOf(
    "id" to id,
    "kind" to kind,
    "title" to title,
    "subtitle" to subtitle,
    "latitude" to latitude,
    "longitude" to longitude,
    "updatedAtEpochSeconds" to updatedAtEpochSeconds,
    "attributes" to attributes,
    "payloadJson" to payloadJson,
)
