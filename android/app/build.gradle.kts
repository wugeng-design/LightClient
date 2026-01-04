plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // Google Services 插件 (FCM 推送)
    id("com.google.gms.google-services")
}

android {
    namespace = "ai.walkinlight.light"
    compileSdk = 36  // Android 16 - 支持最新插件
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true  // 启用 core library desugaring
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "ai.walkinlight.light"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 30      // Android 11 - 现代化最低版本
        targetSdk = 36   // Android 16 - 支持最新插件
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // 极光推送配置
        manifestPlaceholders["JPUSH_PKGNAME"] = applicationId as Any
        manifestPlaceholders["JPUSH_APPKEY"] = "YOUR_JPUSH_APPKEY"  // TODO: 替换为实际 AppKey
        manifestPlaceholders["JPUSH_CHANNEL"] = "developer-default"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")

    // Firebase BOM (版本统一管理)
    implementation(platform("com.google.firebase:firebase-bom:33.7.0"))
    implementation("com.google.firebase:firebase-messaging-ktx")
}
