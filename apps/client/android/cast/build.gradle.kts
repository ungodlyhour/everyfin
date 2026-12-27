import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "org.everyfin.cast"
    compileSdk = 37

    defaultConfig {
        minSdk = 25
    }

    // Nothing else is ever built.
    testBuildType = "release"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-cast-framework:23.0.0")
    // It asks for a beta of this, which ends the app over some of what other apps offer as devices.
    implementation("androidx.mediarouter:mediarouter:1.9.1")
    testImplementation("junit:junit:4.13.2")
}
