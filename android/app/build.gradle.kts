import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.medrecall.medrecall"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    if (providers.gradleProperty("medrecallInstrumented").orNull == "true") {
        buildTypes.getByName("debug").applicationIdSuffix = ".instrumented"
        sourceSets.getByName("debug").manifest.srcFile("src/instrumented/AndroidManifest.xml")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        providers.gradleProperty("medrecallTestAbi").orNull?.let { ndk.abiFilters.add(it) }
        applicationId = "app.medrecall.medrecall"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (rootProject.file("key.properties").exists()) {
            val localKey = Properties().apply {
                rootProject.file("key.properties").inputStream().use { load(it) }
            }
            create("privateRelease") {
                storeFile = file(localKey.getProperty("storeFile"))
                storePassword = localKey.getProperty("storePassword")
                keyAlias = localKey.getProperty("keyAlias")
                keyPassword = localKey.getProperty("keyPassword")
            }
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("privateRelease")
        }
    }
}

flutter {
    source = "../.."
}
