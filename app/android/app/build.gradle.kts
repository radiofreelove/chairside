import java.io.File
import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun resolveSigningValue(propertyKey: String, envKey: String): String? {
    val fromFile = keystoreProperties.getProperty(propertyKey)?.trim()
    if (!fromFile.isNullOrEmpty()) return fromFile
    val fromEnv = System.getenv(envKey)?.trim()
    if (!fromEnv.isNullOrEmpty()) return fromEnv
    return null
}

val releaseStorePath = resolveSigningValue("storeFile", "CHAIRSIDE_KEYSTORE_PATH")
val releaseStorePassword = resolveSigningValue("storePassword", "CHAIRSIDE_KEYSTORE_PASSWORD")
val releaseKeyAlias = resolveSigningValue("keyAlias", "CHAIRSIDE_KEY_ALIAS")
val releaseKeyPassword = resolveSigningValue("keyPassword", "CHAIRSIDE_KEY_PASSWORD")

val releaseStoreFile: File? = releaseStorePath?.let { path ->
    val candidate = File(path)
    if (candidate.isAbsolute) candidate else rootProject.file(path)
}

val requireReleaseSigning =
    project.findProperty("requireReleaseSigning")?.toString()?.equals("true", ignoreCase = true) == true

val hasReleaseSigning =
    releaseStoreFile != null &&
        releaseStoreFile.exists() &&
        releaseStorePassword != null &&
        releaseKeyAlias != null &&
        releaseKeyPassword != null

if (requireReleaseSigning && !hasReleaseSigning) {
    val missing = mutableListOf<String>()
    if (releaseStorePath == null) {
        missing.add("storeFile / CHAIRSIDE_KEYSTORE_PATH")
    } else if (releaseStoreFile == null || !releaseStoreFile.exists()) {
        missing.add("existing keystore file at '$releaseStorePath'")
    }
    if (releaseStorePassword == null) missing.add("storePassword / CHAIRSIDE_KEYSTORE_PASSWORD")
    if (releaseKeyAlias == null) missing.add("keyAlias / CHAIRSIDE_KEY_ALIAS")
    if (releaseKeyPassword == null) missing.add("keyPassword / CHAIRSIDE_KEY_PASSWORD")
    throw GradleException(
        "Release signing is required (-PrequireReleaseSigning=true), but the following signing inputs are missing or invalid: ${missing.joinToString(", ")}"
    )
}

android {
    namespace = "com.readchairside.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.readchairside.app"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            ndk {
                debugSymbolLevel = "FULL"
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
