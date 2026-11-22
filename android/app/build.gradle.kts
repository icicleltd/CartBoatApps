import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties is git-ignored and points at a keystore
// kept OUTSIDE the repository (see README "Release builds").
val keyProps = Properties().apply {
    // CI can point at a secret file instead: CARTBOAT_KEY_PROPERTIES=/path/key.properties
    val f = rootProject.file(System.getenv("CARTBOAT_KEY_PROPERTIES") ?: "key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

// A release build signed with the debug key can't be updated over a properly
// signed one and can't go to the Play Store, so refuse to produce one by accident.
// Escape hatch for local experiments: ALLOW_DEBUG_SIGNED_RELEASE=true.
gradle.taskGraph.whenReady {
    val buildsRelease = allTasks.any { t ->
        t.project == project &&
            t.name.contains("Release", ignoreCase = true) &&
            (t.name.startsWith("assemble") || t.name.startsWith("bundle") || t.name.startsWith("package"))
    }
    if (buildsRelease && !keyProps.containsKey("storeFile") && System.getenv("ALLOW_DEBUG_SIGNED_RELEASE") != "true") {
        throw GradleException(
            "Release build needs android/key.properties (storeFile, storePassword, keyAlias, keyPassword). " +
                "It is missing, so the APK would have been signed with the debug key. " +
                "Create it, or set ALLOW_DEBUG_SIGNED_RELEASE=true for a throw-away local build."
        )
    }
}

android {
    namespace = "com.cartboat.cartboat"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The application ID identifies the app on the Play Store and on devices.
        // It is permanent once published: do not change it.
        applicationId = "com.cartboat.cartboat"
        // Version comes from pubspec.yaml (`version: 1.0.0+1` → name 1.0.0, code 1).
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyProps.containsKey("storeFile")) {
            create("release") {
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keyProps.containsKey("storeFile"))
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")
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
