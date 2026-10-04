plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.reelzo.reelzo"
    compileSdk = flutter.compileSdkVersion
    // Pin the NDK that the (stub) provisioning marker in the SDK declares.
    // No native code is compiled in this project — every native library is
    // prebuilt — but AGP 9 + the Flutter plugin resolve/validate this NDK
    // version eagerly, and pinning it keeps the build NDK-download-free.
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.reelzo.reelzo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // arm64-v8a ONLY distribution: target-platform=android-arm64 filters
        // the engine, the sign pipeline strips every non-arm64 JNI lib at
        // repack, and abiFilters keeps the transform cache arm64-only
        // (multi-ABI exploded AARs blow a 3GB build sandbox). NDK resolution
        // stays NDK-free via the pinned stub + provisioning properties.
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    lint {
        // lintVitalRelease OOM-crashes on 4GB build boxes; the final APK
        // is re-signed + verified externally anyway.
        checkReleaseBuilds = false
    }

    packaging {
        // Sandbox has no NDK strip toolchain — gradle skips native stripping;
        // the release pipeline strips ALL .so files post-build instead.
        doNotStrip("**/*.so")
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

// NDK stub environment: native symbol table extraction needs llvm-objcopy
// which is absent; final .so files are stripped post-build via GNU strip.
tasks.whenTaskAdded {
    // The stub NDK has no llvm-objcopy — symbol table extraction is a no-op;
    // the release pipeline strips every .so with GNU strip during repack.
    if (name.contains("extractReleaseNativeSymbolTables") ||
        name.contains("extractDebugNativeSymbolTables")) {
        enabled = false
    }
}
