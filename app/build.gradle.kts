plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.megagramm.app"
    compileSdk = 35
    flavorDimensions += "edition"

    defaultConfig {
        applicationId = "com.megagramm.app"
        minSdk = 23
        targetSdk = 35
        versionCode = 101
        versionName = "1.0.0"
    }

    productFlavors {
        create("user") {
            dimension = "edition"
            applicationId = "com.megagramm.app"
            resValue("string", "app_name", "MegaGramm")
        }
        create("admin") {
            dimension = "edition"
            applicationId = "com.megagramm.admin"
            resValue("string", "app_name", "MegaGramm Admin")
            versionCode = 6
            versionName = "1.3"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

    dependencies {
        implementation("androidx.core:core-ktx:1.13.1")
    }
