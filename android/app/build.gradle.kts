import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties (storePassword, keyPassword, keyAlias, storeFile), kept out of git.
// See https://docs.flutter.dev/deployment/android#configure-signing-in-gradle
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

/** A value of key.properties; fails (naming the key, never its value) when it is missing. */
fun keystoreValue(key: String): String =
    keystoreProperties.getProperty(key)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("android/key.properties has no \"$key\". It needs storePassword, keyPassword, keyAlias and storeFile.")

/** The keystore of key.properties' storeFile: absolute, or relative to android/app or to android/. */
fun releaseStoreFile(): File {
    val path = keystoreValue("storeFile")
    return listOf(file(path), rootProject.file(path)).firstOrNull { it.exists() }
        ?: throw GradleException("The keystore named by storeFile in android/key.properties was not found.")
}

android {
    namespace = "id.yumi.motorcyclecare"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs core library desugaring
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "id.yumi.motorcyclecare"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreValue("keyAlias")
                keyPassword = keystoreValue("keyPassword")
                storeFile = releaseStoreFile()
                storePassword = keystoreValue("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Never the debug key: without key.properties a release build stops (see below).
            if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

// Debug builds work without key.properties; a release build without it fails with this message instead of
// being signed with the debug key.
gradle.taskGraph.whenReady {
    if (!hasReleaseKeystore && allTasks.any { it.project == project && it.name.contains("Release") }) {
        throw GradleException(
            "Release build needs android/key.properties (storePassword, keyPassword, keyAlias, storeFile) and its " +
                "keystore. See https://docs.flutter.dev/deployment/android#configure-signing-in-gradle",
        )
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
