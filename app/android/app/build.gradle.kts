import java.util.Properties

// chave de assinatura: arquivo android/key.properties, que nunca entra no git
val arquivoDaChave = rootProject.file("key.properties")
val chave = Properties().apply { if (arquivoDaChave.exists()) arquivoDaChave.inputStream().use { load(it) } }

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "br.com.pharos.app"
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
        applicationId = "br.com.pharos.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (arquivoDaChave.exists()) {
            create("release") {
                keyAlias = chave.getProperty("keyAlias")
                keyPassword = chave.getProperty("keyPassword")
                storeFile = file(chave.getProperty("storeFile"))
                storePassword = chave.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
            // sem redução de código: evita que plugins se comportem diferente só na versão final
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

gradle.taskGraph.whenReady {
    if (!arquivoDaChave.exists() && allTasks.any { it.project == project && it.name == "assembleRelease" }) {
        throw GradleException("Falta android/key.properties com a chave de assinatura: veja docs/INSTALAR_APP.md")
    }
}

flutter {
    source = "../.."
}
