package com.jigyasa.app.extensions

import android.content.Context
import com.jigyasa.extensions.api.ExtensionResult
import com.jigyasa.extensions.api.TransitRecord
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

internal class ExtensionHostController(context: Context) {
    private val repositoryManager = ExtensionRepositoryManager(context.applicationContext)
    private val sourceManager = SourceManager(context.applicationContext)
    private val mutableState = MutableStateFlow<Map<String, Any?>>(emptyMap())
    val state: StateFlow<Map<String, Any?>> = mutableState.asStateFlow()

    init {
        repositoryManager.onSnapshotChanged = ::publish
    }

    suspend fun initialize() {
        repositoryManager.initialize()
        sourceManager.reload(repositoryManager.snapshot.value.installed)
        publish()
    }

    suspend fun dispatch(method: String, args: Map<String, Any?>): Any? {
        val result: Any? = when (method) {
            "getState" -> state.value.ifEmpty { snapshotMap() }
            "refresh" -> {
                repositoryManager.refresh()
                sourceManager.reload(repositoryManager.snapshot.value.installed)
                snapshotMap()
            }
            "reload" -> {
                sourceManager.reload(repositoryManager.snapshot.value.installed)
                snapshotMap()
            }
            "addRepository" -> {
                repositoryManager.addRepository(
                    args["url"]?.toString().orEmpty(),
                    args["signerSha256"]?.toString().orEmpty(),
                )
                snapshotMap()
            }
            "removeRepository" -> {
                repositoryManager.removeRepository(args["url"]?.toString().orEmpty())
                snapshotMap()
            }
            "install" -> {
                repositoryManager.install(args["pkg"]?.toString().orEmpty())
                sourceManager.reload(repositoryManager.snapshot.value.installed)
                snapshotMap()
            }
            "uninstall" -> {
                val id = args["id"]?.toString().orEmpty()
                sourceManager.unload(id)
                repositoryManager.uninstall(id)
                snapshotMap()
            }
            "search" -> extensionResult(sourceManager.search(
                args["id"]?.toString().orEmpty(),
                args["query"]?.toString().orEmpty(),
                stringMap(args["config"]),
            ))
            "fetchDetails" -> extensionResult(sourceManager.details(
                args["id"]?.toString().orEmpty(),
                args["itemId"]?.toString().orEmpty(),
                stringMap(args["config"]),
            ))
            "fetchItems" -> extensionResult(sourceManager.items(
                args["id"]?.toString().orEmpty(),
                args["itemId"]?.toString().orEmpty(),
                stringMap(args["config"]),
            ))
            else -> throw IllegalArgumentException("Unknown extension action: $method")
        }
        publish()
        return result
    }

    private fun snapshotMap(): Map<String, Any?> {
        val snapshot = repositoryManager.snapshot.value
        val installedByPkg = snapshot.installed.associateBy { it.pkg }
        val indexById = snapshot.available.associateBy { it.id }
        val loadedIds = sourceManager.loaded.value.mapTo(mutableSetOf()) { it.id }
        val loadErrors = sourceManager.errors.value
        return mapOf(
            "repositories" to snapshot.repositories.map {
                mapOf("url" to it.url, "signerSha256" to it.signerSha256, "bundled" to it.bundled)
            },
            "installed" to snapshot.installed.map { installed ->
                val indexed = indexById[installed.id]
                mapOf(
                    "id" to installed.id, "name" to installed.name, "pkg" to installed.pkg,
                    "version" to installed.version, "versionCode" to installed.versionCode,
                    "repositoryUrl" to installed.repositoryUrl,
                    "provider" to installed.provider.ifBlank { indexed?.provider.orEmpty() },
                    "description" to installed.description.ifBlank { indexed?.description.orEmpty() },
                    "homepage" to installed.homepage.ifBlank { indexed?.homepage.orEmpty() },
                    "apiBaseUrl" to installed.apiBaseUrl.ifBlank { indexed?.apiBaseUrl.orEmpty() },
                    "loaded" to (installed.id in loadedIds),
                    "loadError" to loadErrors[installed.id],
                )
            },
            "available" to snapshot.available.map { entry ->
                val installed = installedByPkg[entry.pkg]
                mapOf(
                    "id" to entry.id, "name" to entry.name, "pkg" to entry.pkg,
                    "version" to entry.version, "versionCode" to entry.versionCode,
                    "repositoryUrl" to entry.repositoryUrl,
                    "installedVersionCode" to installed?.versionCode,
                    "updateAvailable" to (installed != null && entry.versionCode > installed.versionCode),
                )
            },
            "downloading" to snapshot.downloading,
            "downloadProgress" to snapshot.downloadProgress,
            "error" to snapshot.error,
        )
    }

    private fun publish() { mutableState.value = snapshotMap() }

    private fun stringMap(value: Any?): Map<String, String> =
        (value as? Map<*, *>)?.entries?.associate { it.key.toString() to it.value.toString() } ?: emptyMap()

    private fun extensionResult(result: ExtensionResult<*>): Any = when (result) {
        is ExtensionResult.Success<*> -> {
            val value: Any? = result.value
            val data: Any? = when (value) {
                is List<*> -> value.mapNotNull { (it as? TransitRecord)?.toMap() }
                is TransitRecord -> value.toMap()
                else -> value
            }
            mapOf(
                "success" to true,
                "cached" to result.cached,
                "data" to data,
            )
        }
        is ExtensionResult.Failure -> mapOf(
            "success" to false,
            "error" to mapOf("code" to result.error.code, "message" to result.error.message, "retryable" to result.error.retryable),
        )
    }

    private fun TransitRecord.toMap(): Map<String, Any?> = mapOf(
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
}
