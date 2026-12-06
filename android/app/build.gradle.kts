import java.net.URI
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Keep the demo build usable without access to the institution's Firebase project.
if (file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
}

val releaseProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.isFile) {
    signingFile.inputStream().use { releaseProperties.load(it) }
}

android {
    namespace = "com.example.barcode_app_mywork"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.barcode_app_mywork"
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
        create("release") {
            val location = releaseProperties.getProperty("storeFile")
            if (!location.isNullOrBlank()) storeFile = file(location)
            storePassword = releaseProperties.getProperty("storePassword")
            keyAlias = releaseProperties.getProperty("keyAlias")
            keyPassword = releaseProperties.getProperty("keyPassword")
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

val encodedDefines = providers.gradleProperty("dart-defines").orElse("")
val hasReleaseKey = listOf("storeFile", "keyAlias", "keyPassword", "storePassword").all {
    !releaseProperties.getProperty(it).isNullOrBlank()
} && !releaseProperties.getProperty("keyAlias").equals("androiddebugkey", ignoreCase = true) &&
    !releaseProperties.getProperty("storeFile", "").endsWith("debug.keystore", ignoreCase = true)

val verifyReleaseSettings = tasks.register("verifyReleaseSettings") {
    doLast {
        check(hasReleaseKey) { "Configure the institution's release key in android/key.properties." }
        val url = encodedDefines.get().split(",").filter { it.isNotBlank() }
            .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
            .lastOrNull { it.startsWith("API_BASE_URL=") }?.substringAfter("=")
        val uri = url?.let { runCatching { URI(it) }.getOrNull() }
        check(uri != null && uri.scheme.equals("https", ignoreCase = true) &&
                !uri.host.isNullOrBlank() && uri.userInfo == null &&
                uri.query == null && uri.fragment == null) {
            "Set a valid HTTPS API_BASE_URL for the release build."
        }
    }
}
tasks.configureEach {
    if (name == "preReleaseBuild" || name == "validateSigningRelease") {
        dependsOn(verifyReleaseSettings)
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
