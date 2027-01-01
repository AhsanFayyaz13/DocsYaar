plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.docsyaar.docs_yaar"
    val officeAssets = rootProject.file("../../.tools/office-assets")
    if (officeAssets.resolve("office/app.js").isFile) {
        sourceSets.getByName("main").assets.srcDir(officeAssets)
        // This viewer already requires WebAssembly for offline conversion.
        // Exclude Internet Explorer fallbacks, retaining all fonts and wasm.
        androidResources.ignoreAssetsPatterns.add("*_ie.js")
        // Slide templates are compiled to theme*/theme.bin. Keep those runtime
        // files and omit only the original authoring decks from the APK.
        val themeSources = officeAssets.resolve("office/vendor/sdkjs/slide/themes/src")
        themeSources.listFiles()?.filter { it.isFile && it.extension == "pptx" }?.forEach {
            androidResources.ignoreAssetsPatterns.add(it.name)
        }
    }
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.docsyaar.docs_yaar"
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

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
