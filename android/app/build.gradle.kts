import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

// Release signing: android/key.properties (not in git) points at the upload keystore.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "uk.co.visualate.mindart"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "uk.co.visualate.mindart"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Two apps from one codebase: build with --flavor mindart or --flavor innerlands.
    // Mind Art keeps its store ID; InnerLands is a separate app (own ID, data and listing).
    // each flavour sets its app name as a resource value (off by default since AGP 9)
    buildFeatures {
        resValues = true
    }

    flavorDimensions += "app"
    productFlavors {
        create("mindart") {
            dimension = "app"
            applicationId = "uk.co.visualate.mindart"
            resValue("string", "app_name", "Mind Art")
        }
        create("innerlands") {
            dimension = "app"
            applicationId = "uk.co.visualate.innerlands"
            resValue("string", "app_name", "Inner Lands")
        }
        // Inner Beasties: for children, offline, no accounts, no Firebase
        create("kids") {
            dimension = "app"
            applicationId = "uk.co.visualate.innerbeasties"
            resValue("string", "app_name", "Inner Beasties")
        }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

// Inner Beasties has no Firebase app (and never starts Firebase): skip the
// google-services step for its variants, which would want a config file.
tasks.matching { it.name.contains("GoogleServices") && it.name.contains("Kids") }.configureEach {
    enabled = false
}
