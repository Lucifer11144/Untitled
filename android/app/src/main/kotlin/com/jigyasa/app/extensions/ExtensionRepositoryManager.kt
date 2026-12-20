package com.jigyasa.app.extensions

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.security.MessageDigest

private val Context.extensionDataStore by preferencesDataStore(name = "extension_repositories")

/** Repository configuration, index cache, APK verification, and local install records. */
internal class ExtensionRepositoryManager(private val context: Context) {
    private val mutableSnapshot = MutableStateFlow(ExtensionSnapshot())
    val snapshot: StateFlow<ExtensionSnapshot> = mutableSnapshot.asStateFlow()
    var onSnapshotChanged: (() -> Unit)? = null

    suspend fun initialize() {
        val prefs = context.extensionDataStore.data.first()
        var repos = parseRepositories(prefs[reposKey].orEmpty())
            .map { it.copy(url = normalizeRepositoryUrl(it.url)) }
            .distinctBy { it.url.lowercase() }
        if (repos.none { it.bundled }) {
            repos = listOf(bundledRepository()) + repos
        }
        // Seed the hosted repository once on first launch. If the user later
        // removes it, `defaultRepositoryDismissed` stays true across restarts
        // so we never resurrect a repository they explicitly removed.
        val hasDefault = repos.any {
            !it.bundled && sameRepositoryUrl(it.url, DEFAULT_REPOSITORY_URL)
        }
        if (!(prefs[defaultRepositoryDismissedKey] ?: false) && !hasDefault) {
            repos = repos + ExtensionRepository(
                url = DEFAULT_REPOSITORY_URL,
                signerSha256 = DEFAULT_REPOSITORY_SIGNER_SHA256,
            )
        }
        saveRepositories(repos)
        val installed = parseInstalled(prefs[installedKey].orEmpty())
        mutableSnapshot.value = mutableSnapshot.value.copy(
            repositories = repos,
            installed = installed,
        )
        refresh()
    }

    suspend fun addRepository(url: String, signerSha256: String) {
        val normalized = normalizeRepositoryUrl(url)
        require(normalized.startsWith("https://", ignoreCase = true) ||
            normalized.startsWith("asset://", ignoreCase = true)) {
            "Repository URLs must use HTTPS (or the bundled asset:// scheme)."
        }
        val fingerprint = signerSha256.trim().uppercase()
        if (!normalized.startsWith("asset://", ignoreCase = true)) {
            require(fingerprint.matches(Regex("[0-9A-F]{64}"))) {
                "Enter the trusted extension signer SHA-256 fingerprint (64 hex characters)."
            }
        }
        val repos = mutableSnapshot.value.repositories
        require(repos.none { sameRepositoryUrl(it.url, normalized) }) {
            "Repository is already added."
        }
        val updated = repos + ExtensionRepository(normalized, fingerprint)
        saveRepositories(updated)
        mutableSnapshot.value = mutableSnapshot.value.copy(repositories = updated, error = null)
        refresh()
    }

    suspend fun removeRepository(url: String) {
        val target = normalizeRepositoryUrl(url)
        if (sameRepositoryUrl(target, DEFAULT_REPOSITORY_URL)) {
            context.extensionDataStore.edit { it[defaultRepositoryDismissedKey] = true }
        }
        val repos = mutableSnapshot.value.repositories.filterNot {
            !it.bundled && sameRepositoryUrl(it.url, target)
        }
        saveRepositories(repos)
        mutableSnapshot.value = mutableSnapshot.value.copy(repositories = repos)
        refresh()
    }

    suspend fun refresh() {
        val available = mutableListOf<ExtensionManifestEntry>()
        var lastError: String? = null
        for (repo in mutableSnapshot.value.repositories) {
            try {
                available += fetchIndex(repo)
            } catch (error: Exception) {
                lastError = error.message ?: "Could not refresh extension repository."
            }
        }
        // A package can exist in both the bundled sample repository and an
        // explicitly added HTTPS repository. Prefer the highest versionCode,
        // and on a tie prefer the non-bundled entry so users actually receive
        // the pinned/signed entry from the repository they added.
        val preferred = available
            .groupBy { it.pkg }
            .values
            .map { candidates ->
                candidates.maxWith(
                    compareBy<ExtensionManifestEntry> { it.versionCode }
                        .thenBy { if (it.repositoryUrl.startsWith("asset://")) 0 else 1 },
                )
            }
        mutableSnapshot.value = mutableSnapshot.value.copy(
            available = preferred,
            error = lastError,
        )
    }

    suspend fun install(pkg: String): InstalledExtension {
        val entry = mutableSnapshot.value.available.firstOrNull { it.pkg == pkg }
            ?: error("Extension is not in a refreshed repository index.")
        mutableSnapshot.value = mutableSnapshot.value.copy(downloading = pkg, downloadProgress = 0, error = null)
        onSnapshotChanged?.invoke()
        try {
            val bytes = readUrl(entry.apkUrl, maxBytes = 80 * 1024 * 1024) { progress ->
                mutableSnapshot.value = mutableSnapshot.value.copy(downloadProgress = progress)
                onSnapshotChanged?.invoke()
            }
            require(sha256(bytes).equals(entry.sha256, ignoreCase = true)) {
                "Extension APK SHA-256 does not match the repository index."
            }
            val destination = File(context.noBackupFilesDir, "extensions/${entry.id}-${entry.versionCode}.apk")
            destination.parentFile?.mkdirs()
            val temporary = File(destination.parentFile, "${destination.name}.part")
            temporary.writeBytes(bytes)
            verifyApk(temporary, entry)
            if (destination.exists()) destination.delete()
            check(temporary.renameTo(destination)) { "Could not move verified extension APK." }
            destination.setReadable(true, true)
            destination.setWritable(false, false)
            destination.setExecutable(false, false)
            val metadata = InstalledExtension(
                id = entry.id,
                name = entry.name,
                pkg = entry.pkg,
                version = entry.version,
                versionCode = entry.versionCode,
                apkPath = destination.absolutePath,
                sha256 = entry.sha256,
                signerSha256 = entry.signerSha256,
                repositoryUrl = entry.repositoryUrl,
                provider = entry.provider,
                description = entry.description,
                homepage = entry.homepage,
                apiBaseUrl = entry.apiBaseUrl,
            )
            val installed = mutableSnapshot.value.installed.filterNot { it.id == metadata.id } + metadata
            saveInstalled(installed)
            mutableSnapshot.value = mutableSnapshot.value.copy(installed = installed, downloading = null, downloadProgress = null)
            onSnapshotChanged?.invoke()
            return metadata
        } catch (error: Exception) {
            mutableSnapshot.value = mutableSnapshot.value.copy(
                downloading = null,
                downloadProgress = null,
                error = error.message ?: "Extension installation failed.",
            )
            onSnapshotChanged?.invoke()
            throw error
        }
    }

    suspend fun uninstall(id: String) {
        val item = mutableSnapshot.value.installed.firstOrNull { it.id == id } ?: return
        File(item.apkPath).setWritable(true, true)
        File(item.apkPath).delete()
        val installed = mutableSnapshot.value.installed.filterNot { it.id == id }
        saveInstalled(installed)
        mutableSnapshot.value = mutableSnapshot.value.copy(installed = installed)
        onSnapshotChanged?.invoke()
    }

    fun setLoaded(items: List<InstalledExtension>) {
        mutableSnapshot.value = mutableSnapshot.value.copy(loaded = items)
        onSnapshotChanged?.invoke()
    }

    private suspend fun fetchIndex(repo: ExtensionRepository): List<ExtensionManifestEntry> {
        val indexUrl = if (repo.url.startsWith("asset://")) repo.url
            else if (repo.url.endsWith("index.json")) repo.url else "${repo.url}/index.json"
        val json = JSONObject(String(readUrl(indexUrl, maxBytes = 2 * 1024 * 1024), Charsets.UTF_8))
        val rows = json.optJSONArray("extensions") ?: JSONArray()
        return (0 until rows.length()).mapNotNull { i ->
            val row = rows.optJSONObject(i) ?: return@mapNotNull null
            val apkUrl = resolveUrl(indexUrl, row.optString("apkUrl"))
            ExtensionManifestEntry(
                name = row.optString("name"),
                pkg = row.optString("pkg"),
                id = row.optString("id", row.optString("pkg")),
                version = row.optString("version"),
                versionCode = row.optLong("versionCode"),
                apkUrl = apkUrl,
                sha256 = row.optString("sha256"),
                signerSha256 = row.optString("signerSha256").uppercase(),
                factoryClass = row.optString("factoryClass"),
                repositoryUrl = repo.url,
                provider = row.optString("provider"),
                description = row.optString("description"),
                homepage = row.optString("homepage"),
                apiBaseUrl = row.optString("apiBaseUrl"),
            ).takeIf { it.name.isNotBlank() && it.pkg.isNotBlank() && it.factoryClass.isNotBlank() && it.sha256.matches(Regex("(?i)[0-9a-f]{64}")) }
        }
    }

    private suspend fun verifyApk(file: File, entry: ExtensionManifestEntry) = withContext(Dispatchers.IO) {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION") PackageManager.GET_SIGNATURES
        }
        @Suppress("DEPRECATION")
        val packageInfo = context.packageManager.getPackageArchiveInfo(file.absolutePath, flags)
            ?: error("Downloaded file is not a readable APK.")
        require(packageInfo.packageName == entry.pkg) { "APK package does not match the index." }
        val apkVersionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION") packageInfo.versionCode.toLong()
        }
        require(apkVersionCode == entry.versionCode) { "APK versionCode does not match the index." }
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageInfo.signingInfo?.apkContentsSigners
        } else {
            @Suppress("DEPRECATION") packageInfo.signatures
        }
        val actual = signatures?.firstOrNull()?.toByteArray()?.let(::sha256)
            ?: error("APK has no verifiable signing certificate.")
        require(entry.signerSha256.matches(Regex("(?i)[0-9a-f]{64}")) && actual.equals(entry.signerSha256, true)) {
            "APK signer fingerprint is not trusted by the repository index."
        }
        val repo = mutableSnapshot.value.repositories.firstOrNull {
            sameRepositoryUrl(it.url, entry.repositoryUrl)
        }
        if (repo != null && !repo.bundled) {
            require(actual.equals(repo.signerSha256, true)) { "APK signer does not match the pinned repository signer." }
        }
    }

    private suspend fun readUrl(
        address: String,
        maxBytes: Int,
        onProgress: (Int) -> Unit = {},
    ): ByteArray = withContext(Dispatchers.IO) {
        if (address.startsWith("asset://")) {
            val path = address.removePrefix("asset://").trimStart('/')
            val bytes = context.assets.open(path).use { it.readBytes() }
            require(bytes.size <= maxBytes) { "Repository file exceeds size limit." }
            onProgress(100)
            return@withContext bytes
        }
        val uri = URI(address)
        require(uri.scheme == "https") { "Only HTTPS extension repositories are allowed." }
        val connection = URL(address).openConnection() as HttpURLConnection
        connection.connectTimeout = 12_000
        connection.readTimeout = 20_000
        connection.setRequestProperty("Accept", "application/json, application/vnd.android.package-archive")
        val code = connection.responseCode
        require(code in 200..299) { "Repository request failed with HTTP $code." }
        val expectedBytes = connection.contentLengthLong
        val bytes = connection.inputStream.use { input ->
            val output = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            var total = 0
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                total += count
                require(total <= maxBytes) { "Repository file exceeds size limit." }
                output.write(buffer, 0, count)
                if (expectedBytes > 0) onProgress(((total * 100L) / expectedBytes).toInt().coerceIn(0, 100))
            }
            output.toByteArray()
        }
        connection.disconnect()
        onProgress(100)
        bytes
    }

    private fun resolveUrl(indexUrl: String, value: String): String {
        require(value.isNotBlank()) { "Repository index entry has no apkUrl." }
        if (value.startsWith("https://") || value.startsWith("asset://")) return value
        if (indexUrl.startsWith("asset://")) {
            val base = indexUrl.substringBeforeLast('/')
            return "$base/${value.trimStart('/')}"
        }
        return URI(indexUrl).resolve(value).toString()
    }

    private suspend fun saveRepositories(items: List<ExtensionRepository>) {
        val json = JSONArray().apply {
            items.forEach { put(JSONObject().put("url", it.url).put("signerSha256", it.signerSha256).put("bundled", it.bundled)) }
        }
        context.extensionDataStore.edit { it[reposKey] = json.toString() }
    }

    private suspend fun saveInstalled(items: List<InstalledExtension>) {
        val json = JSONArray().apply {
            items.forEach { item ->
                put(JSONObject()
                    .put("id", item.id).put("name", item.name).put("pkg", item.pkg)
                    .put("version", item.version).put("versionCode", item.versionCode)
                    .put("apkPath", item.apkPath).put("sha256", item.sha256).put("signerSha256", item.signerSha256)
                    .put("repositoryUrl", item.repositoryUrl)
                    .put("provider", item.provider).put("description", item.description)
                    .put("homepage", item.homepage).put("apiBaseUrl", item.apiBaseUrl))
            }
        }
        context.extensionDataStore.edit { it[installedKey] = json.toString() }
    }

    private fun parseRepositories(raw: String): List<ExtensionRepository> = runCatching {
        val rows = JSONArray(raw)
        (0 until rows.length()).map { i -> rows.getJSONObject(i).let {
            ExtensionRepository(it.getString("url"), it.optString("signerSha256"), it.optBoolean("bundled"))
        } }
    }.getOrDefault(emptyList())

    private fun parseInstalled(raw: String): List<InstalledExtension> = runCatching {
        val rows = JSONArray(raw)
        (0 until rows.length()).mapNotNull { i -> rows.getJSONObject(i).let { item ->
            val file = File(item.optString("apkPath"))
            if (!file.isFile) null else InstalledExtension(
                item.getString("id"), item.getString("name"), item.getString("pkg"),
                item.getString("version"), item.getLong("versionCode"), file.absolutePath,
                item.optString("sha256"), item.optString("signerSha256"), item.optString("repositoryUrl"),
                item.optString("provider"), item.optString("description"),
                item.optString("homepage"), item.optString("apiBaseUrl"),
            )
        } }
    }.getOrDefault(emptyList())

    private companion object {
        val reposKey = stringPreferencesKey("repositories_json")
        val installedKey = stringPreferencesKey("installed_json")
        val defaultRepositoryDismissedKey = booleanPreferencesKey("default_repository_dismissed")

        const val DEFAULT_REPOSITORY_URL = "https://Lucifer11144.github.io/Untitled"
        const val DEFAULT_REPOSITORY_SIGNER_SHA256 =
            "4BC5BDD66EC94FE52B9E5A44D23113B4FCFD818043A02B4F9DE44EEAA72DEA4B"

        fun bundledRepository() = ExtensionRepository(
            url = "asset:///extensions/local/index.json",
            signerSha256 = "",
            bundled = true,
        )

        /** Trim whitespace/trailing slashes and treat a pasted index URL as its base. */
        fun normalizeRepositoryUrl(raw: String): String {
            var value = raw.trim()
            val indexSuffix = "/index.json"
            if (value.endsWith(indexSuffix, ignoreCase = true)) {
                value = value.dropLast(indexSuffix.length)
            }
            while (value.endsWith("/")) value = value.dropLast(1)
            return value
        }

        fun sameRepositoryUrl(left: String, right: String): Boolean =
            normalizeRepositoryUrl(left).equals(normalizeRepositoryUrl(right), ignoreCase = true)

        fun sha256(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes)
            .joinToString("") { "%02X".format(it) }
    }
}
