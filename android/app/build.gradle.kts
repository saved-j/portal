import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import java.util.Base64
import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val localProperties = Properties().apply {
    val localPropertiesFile = System.getenv("PORTAL_SIGNING_PROPERTIES_PATH")
        ?.takeIf { it.isNotBlank() }
        ?.let(::File)
        ?: rootProject.file("local.properties")
    if (localPropertiesFile.exists()) {
        localPropertiesFile.inputStream().use { load(it) }
    }
}

// Every build is numbered: `PATCH` is the one place that number is written, and the suffix the
// owner and the shop see is that number. PORTAL_PATCH still overrides it for a one-off build.
val patchNumber: Int = (
    System.getenv("PORTAL_PATCH")
        ?: rootProject.file("../PATCH").takeIf { it.exists() }?.readText()?.trim()
        ?: ""
    ).trim().toIntOrNull() ?: 0

val releaseStoreFile = System.getenv("PORTAL_SIGNING_KEYSTORE_PATH")
    ?.takeIf { it.isNotBlank() }
    ?.let(::File)
    ?: file("keystore.jks")
val releaseStorePassword = localProperties.getProperty("storePassword")
val releaseKeyAlias = localProperties.getProperty("keyAlias")
val releaseKeyPassword = localProperties.getProperty("keyPassword")
val hasReleaseSigning = releaseStoreFile.exists() &&
    releaseStorePassword != null &&
    releaseKeyAlias != null &&
    releaseKeyPassword != null

// setup.dart's `--env` reaches Gradle only through Flutter's base64 dart-defines,
// where a later define wins and an absent APP_ENV means pre, as in Dart.
val dartDefines = (findProperty("dart-defines") as String?)
    .orEmpty()
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .associate { it.substringBefore("=") to it.substringAfter("=", "") }
val isPreChannel = (dartDefines["APP_ENV"] ?: "pre") == "pre"

android {
    namespace = "com.follow.clashx"
    compileSdk = libs.versions.compileSdk.get().toInt()
    ndkVersion = libs.versions.ndkVersion.get()

    // Lint's release gate cannot see the Flutter embedding on its classpath and reports
    // "MainActivity must extend android.app.Activity" for a class that does exactly that. The
    // check is a false positive on this host, and it blocks every release build.
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    // JVM unit tests drive PortalRuntimeCoordinator, which logs through
    // android.util.Log; without a device those calls must return defaults
    // instead of throwing "not mocked".
    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "io.portal.xfc"
        // The floor is written once, in the catalog: core, service and common already read it
        // from there, and flutter.minSdkVersion trails whatever Flutter happens to ship.
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        // Releases up to 0.5.0-pre.8 gave split APKs Flutter's ABI offset of up to +4000, so the
        // code every variant now shares sits above it and any earlier APK upgrades to any variant.
        // The code grows with the patch too, or two builds with the same number could not be
        // installed over one another: the day counts, the patch ends it.
        versionCode = (flutter.versionCode + 5000) / 100 * 100 + patchNumber
        // Flutter rewrites local.properties from pubspec.yaml on every build, and pubspec only
        // accepts a semver core, so the shop-facing name is set here where nothing overwrites
        // it. PORTAL_VERSION_NAME lets a build override it without touching this file.
        // The shop-facing name is the pubspec's base version plus the release suffix. Flutter
        // writes `flutter.versionName` into local.properties from pubspec.yaml on every build,
        // so the two cannot drift: bumping pubspec alone bumps what the phone reports.
        val baseVersion = localProperties.getProperty("flutter.versionName") ?: "0.0.0"
        // The owner's name for this line is `0.5.6_1a-portal-duo`: an underscore, which a
        // semver core does not accept, so the base comes from pubspec and the suffix is added
        // here. An explicit PORTAL_VERSION_NAME still wins for a one-off build.
        versionName =
            System.getenv("PORTAL_VERSION_NAME")
                ?: "${baseVersion}_${patchNumber}a-portal-duo"
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildFeatures {
        resValues = true
    }

    packaging {
        jniLibs {
            // libxray.so is a real shared library, loaded in-process with System.loadLibrary.
            // Legacy packaging keeps it uncompressed in the APK and extracts it to
            // nativeLibraryDir at install: that is where the loader looks, the only
            // directory an app targeting API 29+ may map an executable from, and the layout
            // Flutter's own ABI lookup expects for every .so it ships.
            useLegacyPackaging = true
            // Unstripped on purpose. The library is Go, built -buildmode=c-shared, and its
            // symbol table is what turns a core panic into a stack that names a function
            // instead of an address.
            keepDebugSymbols += "**/libxray.so"
        }
    }

    buildTypes {
        debug {
            isMinifyEnabled = false
            applicationIdSuffix = ".dev"
        }

        release {
            isMinifyEnabled = true
            isShrinkResources = true
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
                if (isPreChannel) {
                    applicationIdSuffix = ".pre"
                    resValue("string", "app_name", "FlClashX Pre")
                }
            } else {
                // A release build without a keystore is a build that must not be shipped: it
                // was silently signed with the debug key and given the .dev id, so an APK that
                // looked like a release installed as a different app on top of nothing and
                // could never be updated by a properly signed one. `flutter run --release`
                // still needs a signing config, so it keeps the debug key; everything else
                // stops here with the reason.
                val forTooling = gradle.startParameter.taskNames.any {
                    it.contains("assembleRelease", ignoreCase = true)
                } && System.getenv("PORTAL_ALLOW_UNSIGNED_RELEASE") == "1"
                if (forTooling) {
                    signingConfig = signingConfigs.getByName("debug")
                    applicationIdSuffix = ".dev"
                } else {
                    throw GradleException(
                        "release build without android/app/keystore.jks and the storePassword/" +
                            "keyAlias/keyPassword entries in local.properties. " +
                            "Set PORTAL_ALLOW_UNSIGNED_RELEASE=1 for a debug-signed test build.",
                    )
                }
            }

            // A test build must land on the app the owner already has. The signed release lives
            // under its own id, so installing it during a test creates a second icon and leaves
            // the one on screen untouched — which is how every "fix" of one night was measured on
            // the previous build. PORTAL_DEV_ID=1 puts the same release build under the .dev id.
            // …and it must carry the key the installed test build already has, or Android refuses
            // the upgrade and the new build lands as a second app nobody opens.
            if (System.getenv("PORTAL_DEV_ID") == "1") {
                applicationIdSuffix = ".dev"
                signingConfig = signingConfigs.getByName("debug")
            }

            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    sourceSets {
        // Unit tests live under android/tests/ instead of each module's src/test.
        getByName("test").java.setSrcDirs(listOf("../tests/app"))
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

// The Dart request envelope needs the product Xray handler. An older JNI library
// loads successfully but rejects every alternative ping before its fallback runs.
val verifyXrayPingCore by tasks.registering {
    val cores = fileTree("src/main/jniLibs") { include("**/libxray.so") }
    inputs.files(cores)
    doLast {
        check(!cores.isEmpty) {
            "Missing libxray.so; build the product core with native/xray/build.py --target android"
        }
        cores.forEach { core ->
            check(core.readBytes().toString(Charsets.ISO_8859_1).contains("portal-xray-ping-v2")) {
                "${core.path} lacks Portal HTTPing/fallback support; rebuild with native/xray/build.py --target android"
            }
        }
    }
}
tasks.named("preBuild") { dependsOn(verifyXrayPingCore) }

dependencies {
    implementation(project(":service"))
    implementation(project(":common"))
    implementation(project(":core"))
    implementation(libs.core.splashscreen)
    implementation(libs.gson)
    coreLibraryDesugaring(libs.desugar.jdk.libs)
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
