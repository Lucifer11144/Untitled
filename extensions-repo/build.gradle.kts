import com.android.build.api.dsl.ApplicationExtension
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension
import java.util.Properties

plugins {
    id("com.android.application") version "9.3.1" apply false
    id("com.android.library") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

subprojects {
    // Keep every artifact under extensions-repo/build/<module> so the signing
    // script can find release outputs deterministically.
    layout.buildDirectory.set(rootProject.layout.buildDirectory.dir(name))

    if (path.startsWith(":extensions:")) {
        val metadataFile = project.file("extension.properties")
        val metadata = Properties().apply {
            require(metadataFile.isFile) { "Missing $metadataFile" }
            metadataFile.inputStream().use { load(it) }
        }

        fun required(key: String): String =
            metadata.getProperty(key)?.trim()?.takeIf { it.isNotEmpty() }
                ?: error("extension.properties is missing '$key'")

        val packageId = required("package")
        val extensionId = required("id")
        val extensionName = required("name")
        val extensionLabel = required("label")
        val extensionVersion = required("version")
        val extensionVersionCode = required("versionCode").toInt()
        val extensionFactory = required("factoryClass")
        val extensionBaseUrl = required("baseUrl")

        plugins.withId("com.android.application") {
            extensions.configure<ApplicationExtension> {
                namespace = packageId
                compileSdk = 36

                defaultConfig {
                    applicationId = packageId
                    minSdk = 24
                    targetSdk = 36
                    versionCode = extensionVersionCode
                    versionName = extensionVersion

                    manifestPlaceholders["extensionId"] = extensionId
                    manifestPlaceholders["extensionLabel"] = extensionLabel
                    manifestPlaceholders["extensionFactory"] = extensionFactory

                    buildConfigField("String", "EXTENSION_ID", "\"$extensionId\"")
                    buildConfigField("String", "EXTENSION_NAME", "\"$extensionName\"")
                    buildConfigField("String", "EXTENSION_VERSION", "\"$extensionVersion\"")
                    buildConfigField("String", "EXTENSION_BASE_URL", "\"$extensionBaseUrl\"")
                }

                buildFeatures {
                    buildConfig = true
                }

                sourceSets.getByName("main").manifest.srcFile(
                    rootProject.file("manifest/AndroidManifest.xml").absolutePath,
                )

                compileOptions {
                    sourceCompatibility = JavaVersion.VERSION_17
                    targetCompatibility = JavaVersion.VERSION_17
                }
            }

            dependencies.add("compileOnly", project(":extension-api"))
        }

        plugins.withId("org.jetbrains.kotlin.android") {
            extensions.configure<KotlinAndroidProjectExtension> {
                compilerOptions {
                    jvmTarget.set(JvmTarget.JVM_17)
                }
            }
        }
    }
}
