plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

fun env(name: String) = System.getenv(name).orEmpty()

android {
    namespace = "app.bliblonas.tv"
    compileSdk = 35

    defaultConfig {
        applicationId = "app.bliblonas.tv"
        minSdk = 26
        targetSdk = 35
        versionCode = env("GITHUB_RUN_NUMBER").toIntOrNull() ?: 1
        versionName = "1.0"
        buildConfigField("String", "TMDB_KEY", "\"${env("TMDB_KEY")}\"")
        buildConfigField("String", "OPENSUBTITLES_KEY", "\"${env("OPENSUBTITLES_KEY")}\"")
    }
    signingConfigs {
        // Clé stable (secret du dépôt) : une mise à jour s'installe par-dessus sans rien perdre.
        create("stable") {
            val file = env("KEYSTORE_FILE")
            if (file.isNotEmpty()) {
                storeFile = File(file)
                storePassword = "bliblonas"
                keyAlias = "bliblonas"
                keyPassword = "bliblonas"
            }
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = if (env("KEYSTORE_FILE").isNotEmpty()) signingConfigs.getByName("stable")
            else signingConfigs.getByName("debug")
            ndk { abiFilters += listOf("arm64-v8a", "armeabi-v7a") }
        }
        debug {
            // L'émulateur est en x86.
            ndk { abiFilters += listOf("x86", "x86_64") }
        }
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    packaging {
        resources.excludes += listOf("META-INF/versions/**", "META-INF/DEPENDENCIES", "META-INF/LICENSE*", "META-INF/NOTICE*", "META-INF/*.SF", "META-INF/*.DSA", "META-INF/*.RSA")
        jniLibs.useLegacyPackaging = true
    }
}

dependencies {
    implementation(project(":core"))
    implementation(platform("androidx.compose:compose-bom:2024.12.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.tv:tv-material:1.0.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.security:security-crypto:1.0.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("io.coil-kt:coil-compose:2.7.0")
    implementation("org.videolan.android:libvlc-all:3.6.0")
}
