import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

fun wish(name: String): String? = System.getenv(name)?.takeIf { it.isNotEmpty() }

/** Another app beside the real one, with settings of its own, as tool/build_android.sh makes for development. */
val suffix = wish("APP_SUFFIX")

/** Whether Android Auto may have the pages on the screen of a car. See tool/build_android.sh. */
val isForCarScreen = wish("CAR_SCREEN") == "yes"

/** Whether it is an app of its own for that, beside the usual one: APP_SUFFIX=car with CAR_SCREEN=yes. */
val isCarApp = isForCarScreen && suffix == "car"

/** Whether this goes to a shop, which sees to new versions itself. See tool/build_android.sh. */
val isForShops = wish("FOR_SHOPS") == "yes"

/** Whether Google's own code for casting is in it, which is all in the module `cast`. See tool/env.sh. */
val hasGoogleCast = wish("GOOGLE_CAST") == "yes"

// Android's compiler otherwise makes one class of several small ones that never meet, Google's and ours among them, and 33 of
// Google's were loaded with every start. tool/google_cast.py looks whether it still listens to this.
if (hasGoogleCast) {
    System.setProperty("com.android.tools.r8.disableHorizontalClassMerging", "true")
}

/** A folder outside of this repository, with a key and what opens it. See tool/build_android.sh. */
val keyFolder = wish("ANDROID_KEYS")?.let(::File)

android {
    namespace = "org.everyfin"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion
    // Of the system of a car, which has it itself. Nothing of it is in the app.
    useLibrary("android.car")

    defaultConfig {
        applicationId = "org.everyfin"
        applicationIdSuffix = suffix?.let { ".$it" }
        manifestPlaceholders["label"] = if (suffix == null) "Everyfin" else if (isCarApp) "Everyfin video" else "Everyfin ($suffix)"
        // Android 7.1. Newer than 16 would have to ask before it may look for servers at home.
        minSdk = 25
        targetSdk = 36
        versionName = flutter.versionName
        // Android only goes by this number, and installs nothing over a higher one. See build_number in tool/env.sh.
        versionCode = flutter.versionCode
    }

    signingConfigs {
        if (keyFolder != null) {
            create("release") {
                val access = Properties()
                File(keyFolder, "key.properties").inputStream().use(access::load)
                storeFile = File(keyFolder, access.getProperty("storeFile"))
                storePassword = access.getProperty("storePassword")
                keyAlias = access.getProperty("keyAlias")
                keyPassword = access.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (keyFolder == null) "debug" else "release")
        }
    }

    if (isForCarScreen) {
        sourceSets.getByName("release").manifest.srcFile("src/${if (isCarApp) "carApp" else "carScreen"}/AndroidManifest.xml")
    }
    if (isForShops) {
        sourceSets.getByName("release").manifest.srcFile("src/shops/AndroidManifest.xml")
    }

    sourceSets.getByName("main").java.srcDir(if (hasGoogleCast) "src/google/kotlin" else "src/noGoogle/kotlin")
    if (hasGoogleCast) {
        sourceSets.getByName("test").java.srcDir("src/testGoogle/kotlin")
    }

    // Nothing else is ever built.
    testBuildType = "release"
    // tool/build_android.sh puts the library of `DiscDolbyVision.kt` there, as it is for this PC.
    testOptions.unitTests.all { it.systemProperty("java.library.path", file("src/test/library").path) }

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

flutter {
    source = "../.."
}

val media3 = "1.11.2"

dependencies {
    implementation("androidx.media3:media3-exoplayer:$media3")
    implementation("androidx.media3:media3-exoplayer-hls:$media3")
    implementation("androidx.media3:media3-session:$media3")
    // Finds a code in a picture. It knows nothing of cameras, and asks nobody.
    implementation("com.google.zxing:core:3.5.4")
    if (hasGoogleCast) {
        implementation(project(":cast"))
    }
    testImplementation("junit:junit:4.13.2")
}
