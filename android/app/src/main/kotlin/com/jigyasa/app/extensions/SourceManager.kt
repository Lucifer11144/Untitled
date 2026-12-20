package com.jigyasa.app.extensions

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import dalvik.system.PathClassLoader
import com.jigyasa.extensions.api.ExtensionFactory
import com.jigyasa.extensions.api.ExtensionResult
import com.jigyasa.extensions.api.ExtensionSource
import com.jigyasa.extensions.api.TransitRecord
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import java.io.File
import java.security.MessageDigest

/** Loads only installed, checksum- and signer-verified extension APKs. */
internal class SourceManager(private val context: Context) {
    private val classLoaders = mutableMapOf<String, PathClassLoader>()
    private val sourceMap = mutableMapOf<String, Pair<InstalledExtension, ExtensionSource>>()
    private val mutableLoaded = MutableStateFlow<List<InstalledExtension>>(emptyList())
    val loaded: StateFlow<List<InstalledExtension>> = mutableLoaded.asStateFlow()
    private val mutableSources = MutableStateFlow<List<com.jigyasa.extensions.api.ExtensionSource>>(emptyList())
    val sources: StateFlow<List<com.jigyasa.extensions.api.ExtensionSource>> = mutableSources.asStateFlow()
    private val mutableErrors = MutableStateFlow<Map<String, String>>(emptyMap())
    val errors: StateFlow<Map<String, String>> = mutableErrors.asStateFlow()

    suspend fun reload(installed: List<InstalledExtension>) = withContext(Dispatchers.IO) {
        val next = mutableMapOf<String, Pair<InstalledExtension, ExtensionSource>>()
        val nextLoaders = mutableMapOf<String, PathClassLoader>()
        val errors = mutableMapOf<String, String>()
        installed.forEach { item ->
            try {
                val apk = File(item.apkPath)
                require(apk.isFile) { "Missing extension APK: ${item.name}" }
                require(apk.canRead() && !apk.canWrite()) { "Extension APK must be read-only before loading." }
                val actualHash = MessageDigest.getInstance("SHA-256").digest(apk.readBytes())
                    .joinToString("") { "%02X".format(it) }
                require(actualHash.equals(item.sha256, ignoreCase = true)) { "Installed APK checksum verification failed." }
                verifySigner(apk, item.signerSha256)
                val info = archiveInfo(apk)
                require(info.packageName == item.pkg) { "Installed APK package does not match installed record." }
                val installedVersionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    info.longVersionCode
                } else {
                    @Suppress("DEPRECATION") info.versionCode.toLong()
                }
                require(installedVersionCode == item.versionCode) { "Installed APK versionCode does not match installed record." }
                val app = info.applicationInfo ?: error("APK has no application metadata.")
                app.sourceDir = apk.absolutePath
                app.publicSourceDir = apk.absolutePath
                val meta = app.metaData ?: error("APK has no extension metadata.")
                val apiVersion = when (val value = meta.get("com.jigyasa.extension.api")) {
                    is Number -> value.toInt()
                    is String -> value.trim().toIntOrNull()
                    else -> null
                }
                require(apiVersion == 1) { "Unsupported Extension API version." }
                require(meta.getString("com.jigyasa.extension.id") == item.id) { "Extension id does not match installed record." }
                val factoryName = meta.getString("com.jigyasa.extension.factory")
                    ?: error("APK does not declare an ExtensionFactory.")
                val loader = PathClassLoader(apk.absolutePath, context.classLoader)
                val factoryClass = loader.loadClass(factoryName)
                require(ExtensionFactory::class.java.isAssignableFrom(factoryClass)) {
                    "Declared factory does not implement ExtensionFactory."
                }
                val factory = factoryClass.getDeclaredConstructor().newInstance() as ExtensionFactory
                val source = factory.create()
                require(source.id == item.id) { "Extension implementation id mismatch." }
                next[item.id] = item to source
                nextLoaders[item.id] = loader
            } catch (error: Throwable) {
                val message = error.message?.takeIf { it.isNotBlank() }
                    ?: error::class.java.simpleName
                errors[item.id] = message
                Log.w("VoyagerExtensions", "Could not load extension ${item.id}: $message", error)
            }
        }
        synchronized(this@SourceManager) {
            sourceMap.clear()
            sourceMap.putAll(next)
            classLoaders.clear()
            classLoaders.putAll(nextLoaders)
            mutableLoaded.value = next.values.map { it.first }
            mutableSources.value = next.values.map { it.second }
            mutableErrors.value = errors
        }
    }

    suspend fun search(id: String, query: String, config: Map<String, String>): ExtensionResult<List<TransitRecord>> {
        val source = source(id) ?: return missing(id)
        source.configure(config)
        return source.search(query)
    }

    suspend fun details(id: String, itemId: String, config: Map<String, String>): ExtensionResult<TransitRecord> {
        val source = source(id) ?: return missing(id)
        source.configure(config)
        return source.fetchDetails(itemId)
    }

    suspend fun items(id: String, itemId: String, config: Map<String, String>): ExtensionResult<List<TransitRecord>> {
        val source = source(id) ?: return missing(id)
        source.configure(config)
        return source.fetchItems(itemId)
    }

    fun unload(id: String) {
        synchronized(this) {
            sourceMap.remove(id)
            classLoaders.remove(id)
            mutableLoaded.value = sourceMap.values.map { it.first }
            mutableSources.value = sourceMap.values.map { it.second }
            mutableErrors.value = mutableErrors.value - id
        }
    }

    private fun source(id: String): ExtensionSource? = synchronized(this) { sourceMap[id]?.second }

    private fun missing(id: String) = ExtensionResult.Failure(
        com.jigyasa.extensions.api.ExtensionError("NOT_LOADED", "Extension '$id' is not loaded.")
    )

    private fun verifySigner(apk: File, expected: String) {
        val info = archiveInfo(apk)
        val certificates = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else {
            @Suppress("DEPRECATION") info.signatures
        }
        val digest = certificates?.firstOrNull()?.toByteArray()?.let {
            MessageDigest.getInstance("SHA-256").digest(it).joinToString("") { byte -> "%02X".format(byte) }
        } ?: error("APK has no signing certificate.")
        require(digest.equals(expected, ignoreCase = true)) { "Installed APK signer verification failed." }
    }

    @Suppress("DEPRECATION")
    private fun archiveInfo(apk: File) = context.packageManager.getPackageArchiveInfo(
        apk.absolutePath,
        PackageManager.GET_META_DATA or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) PackageManager.GET_SIGNING_CERTIFICATES
            else PackageManager.GET_SIGNATURES),
    ) ?: error("Could not inspect extension APK.")
}
