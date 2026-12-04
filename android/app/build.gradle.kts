import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: from environment (GitHub Actions secrets) or android/key.properties (local, git-ignored).
// Never commit a keystore or passwords. See docs/release-checklist.md.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun secret(env: String, prop: String): String? = System.getenv(env) ?: keyProps.getProperty(prop)
val hasReleaseKey = secret("ANDROID_KEYSTORE_PATH", "storeFile") != null

android {
    namespace = "com.elmahdi.englishak"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }

    defaultConfig {
        applicationId = "com.elmahdi.englishak"
        minSdk = maxOf(flutter.minSdkVersion, 23)   // record/just_audio; covers Android 6+
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (hasReleaseKey) {
                storeFile = file(secret("ANDROID_KEYSTORE_PATH", "storeFile")!!)
                storePassword = secret("ANDROID_KEYSTORE_PASSWORD", "storePassword")
                keyAlias = secret("ANDROID_KEY_ALIAS", "keyAlias")
                keyPassword = secret("ANDROID_KEY_PASSWORD", "keyPassword")
            }
        }
    }

    // play   : Google Play AAB — no payment/purchase UI (lib/core/config.dart reads appFlavor)
    // direct : website APK — pay instructions + WhatsApp support; book 1 bundled, books 2–3 downloadable
    // all    : website APK with all three books bundled (pubspec assets with `flavors: [all]`)
    flavorDimensions += "dist"
    productFlavors {
        create("play") { dimension = "dist" }
        create("direct") { dimension = "dist" }
        create("all") { dimension = "dist" }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

flutter {
    source = "../.."
}
