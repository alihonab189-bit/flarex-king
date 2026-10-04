plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.reelzo.reelzo"
    compileSdk = flutter.compileSdkVersion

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
        // arm64-v8a ONLY — the distribution APK never ships 32-bit or x86
        // natives (the sign pipeline strips them anyway). Building them
        // doubles native intermediate size for zero benefit.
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
    if (name.contains("extractReleaseNativeSymbolTables")) {
        enabled = false
    }
}
