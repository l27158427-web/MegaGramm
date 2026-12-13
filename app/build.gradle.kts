plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.megagramm.app"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.megagramm.app"
        minSdk = 23
        targetSdk = 35
        versionCode = 2
        versionName = "0.4.1"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}
