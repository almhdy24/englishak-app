import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins (Flutter 3.47 template).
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

    // Both flavors bundle all three books (fully offline). lib/core/config.dart reads appFlavor.
    // play   : Google Play AAB — consumption-only: key entry only; no purchase flow, prices, website or WhatsApp mention
    // direct : website APK — also shows how to get a key + WhatsApp support
    flavorDimensions += "dist"
    productFlavors {
        create("play") { dimension = "dist" }
        create("direct") { dimension = "dist" }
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

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
