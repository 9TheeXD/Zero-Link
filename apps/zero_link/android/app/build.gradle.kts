import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.theexd.zerolink"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "net.yumistack.zerolink"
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

    val keystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
    if (!keystorePath.isNullOrEmpty()) {
        signingConfigs.create("release") {
            storeFile = file(keystorePath)
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("ANDROID_KEY_ALIAS")
            keyPassword = storePassword
        }
    }

    buildFeatures {
        aidl = true
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.getByName(if (keystorePath.isNullOrEmpty()) "debug" else "release")
        }
    }
}

// Plugins ship libraries for every ABI. Without this, an arm64 build installs on 32-bit phones and crashes there.
val abis = mapOf("android-arm" to "armeabi-v7a", "android-arm64" to "arm64-v8a", "android-x64" to "x86_64")
(findProperty("target-platform") as String?)?.split(",")?.let { wanted ->
    androidComponents.onVariants {
        it.packaging.jniLibs.excludes.addAll((abis - wanted.toSet()).values.map { abi -> "lib/$abi/**" })
    }
}

// What only some builds have, each in a folder of its own. The app reads the same flags, see lib/android.dart.
val defines = (findProperty("dart-defines") as String?).orEmpty().split(",")
    .map { String(Base64.getDecoder().decode(it)) }
val parts = mapOf(
    "control" to ("CONTROLLABLE=true" in defines),
    "notices" to ("NOTICES=true" in defines),
    "updates" to ("PLAY=true" !in defines),
).filterValues { it }.keys
for (part in parts) {
    android.sourceSets["main"].java.srcDir("src/$part/kotlin")
    android.sourceSets["main"].res.srcDir("src/$part/res")
    androidComponents.onVariants {
        it.sources.manifests.addStaticManifestFile("src/$part/AndroidManifest.xml")
    }
}

dependencies {
    implementation("dev.rikka.shizuku:api:13.1.5")
    implementation("dev.rikka.shizuku:provider:13.1.5")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
