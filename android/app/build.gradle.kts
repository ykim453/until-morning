plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "kr.yesol.morning"
    compileSdk = 36
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = JavaVersion.VERSION_17.toString() }
    defaultConfig {
        applicationId = "kr.yesol.morning"
        minSdk = 26
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    val pass = System.getenv("MORNING_STORE_PASSWORD")
    if (!pass.isNullOrEmpty()) {
        signingConfigs.create("localRelease") {
            storeFile = file(requireNotNull(System.getenv("MORNING_KEYSTORE")))
            keyAlias = "morning"
            storePassword = pass
            keyPassword = pass
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (pass.isNullOrEmpty()) "debug" else "localRelease")
        }
    }
}
flutter { source = "../.." }
