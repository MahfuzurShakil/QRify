import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.intellicraft.qrify"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.intellicraft.qrify"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Android 15+ 16 KB page size: native .so files stay uncompressed and
    // page-aligned inside the APK/AAB.
    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

// ─── 16 KB page size support ─────────────────────────────────────────────────
// mobile_scanner 5.x pulls ML Kit 17.2.0 and CameraX 1.3.x, whose native
// libraries (libbarhopper_v3.so, libimage_processing_util_jni.so) are only
// 4 KB aligned. ML Kit 17.3.0+ and CameraX 1.4.x ship 16 KB aligned builds.
dependencies {
    implementation("com.google.mlkit:barcode-scanning:17.3.0")
    // FileProvider for one-tap WhatsApp / Messenger sharing (MainActivity)
    implementation("androidx.core:core-ktx:1.13.1")
}

configurations.all {
    resolutionStrategy.eachDependency {
        if (requested.group == "androidx.camera") {
            useVersion("1.4.2")
            because("CameraX 1.4+ native libs are 16 KB page aligned")
        }
    }
}
