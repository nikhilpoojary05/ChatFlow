import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

// Release signing credentials, kept out of version control.
//
// Create android/key.properties (see android/key.properties.example) after
// generating a keystore. When the file is absent the release build falls back
// to the debug key so local builds keep working — but that output is NOT
// publishable: every machine shares the same well-known debug key.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.example.real_time_chat"
    // flutter_secure_storage and flutter_webrtc both compile against 36; the
    // Flutter default lags behind. Android SDKs are backward compatible, so
    // pinning the highest requirement is the documented fix.
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.example.real_time_chat"
        // firebase_messaging and image_picker require minSdk >= 23
        minSdk = 23
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // Debug-signed: installable for testing, rejected by Play.
                signingConfigs.getByName("debug")
            }
            // Left off deliberately. The APK is dominated by AOT-compiled Dart
            // and native WebRTC libraries, which R8 cannot touch, so shrinking
            // buys little here — while reflection-heavy plugins (local
            // notifications, WebRTC JNI) make it a plausible source of crashes
            // that only appear in release builds. proguard-rules.pro is kept
            // ready if you later decide the trade is worth it.
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
    implementation(platform("com.google.firebase:firebase-bom:33.7.0"))
    implementation("androidx.multidex:multidex:2.0.1")
}
