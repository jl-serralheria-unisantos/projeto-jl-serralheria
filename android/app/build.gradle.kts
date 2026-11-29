plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val releaseKeystore = providers.environmentVariable("JL_ANDROID_KEYSTORE").orNull
    ?.takeIf { it.isNotBlank() }?.let { file(it) }
val releaseKeyAlias = providers.environmentVariable("JL_ANDROID_KEY_ALIAS").orNull
    ?.takeIf { it.isNotBlank() }
val releasePassword = providers.environmentVariable("JL_ANDROID_KEYSTORE_PASSWORD").orNull
    ?.takeIf { it.isNotBlank() }

android {
    namespace = "com.example.projeto_jl_serralheria"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.projeto_jl_serralheria"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseKeystore
            storeType = "PKCS12"
            keyAlias = releaseKeyAlias
            storePassword = releasePassword
            keyPassword = releasePassword
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

val releaseSigningConfigured =
    releaseKeystore?.isFile == true && releaseKeyAlias != null && releasePassword != null
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        check(releaseSigningConfigured) {
            "Configure a assinatura release com JL_ANDROID_KEYSTORE, " +
                "JL_ANDROID_KEY_ALIAS e JL_ANDROID_KEYSTORE_PASSWORD."
        }
    }
}

flutter {
    source = "../.."
}
