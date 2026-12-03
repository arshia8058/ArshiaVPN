import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The release key, from android/key.properties (never in Git: CI writes it
// from the repository's secrets). storeFile, storePassword, keyAlias,
// keyPassword.
val releaseKey = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "com.arshia.vpn"
    compileSdk = flutter.compileSdkVersion
    // The NDK installed here (Flutter's default, 28.x, is not).
    ndkVersion = "30.0.16248370"

    // The native libraries (the Go core, Flutter's engine, the app's code)
    // are compressed inside the APK, as zip files are: a third of the
    // download (33 MB to about 14 MB for arm64). Android unpacks them when it
    // installs the app, which takes a little more room on the phone. The
    // files themselves do not change.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    // hev-socks5-tunnel, which the VPN runs (Tun2Socks.kt).
    externalNativeBuild {
        ndkBuild {
            path = file("../hev-socks5-tunnel/Android.mk")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.arshia.vpn"
        // Android 8.0 (API 26) and newer. The core's aar is built for the
        // same level (gomobile bind -androidapi 26, read from this line by
        // .github/workflows/android.yml and scripts/build-android.sh).
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        externalNativeBuild {
            ndkBuild {
                targets += "hev-socks5-tunnel"
                // REV_ID: its version, which it would ask Git for.
                arguments += listOf("REV_ID=2.19.3", "APP_SUPPORT_FLEXIBLE_PAGE_SIZES=true")
                // The class its native methods bind to.
                cFlags += listOf("-O3", "-DPKGNAME=com/arshia/vpn", "-DCLSNAME=Tun2Socks")
            }
        }
    }

    signingConfigs {
        create("release") {
            if (!releaseKey.isEmpty) {
                storeFile = file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Signed with the release key; without key.properties (a fork,
            // a machine without the key) with the debug key, which cannot
            // update an installed release.
            signingConfig = signingConfigs.getByName(if (releaseKey.isEmpty) "debug" else "release")
            // The rules are wired but shrinking stays off: Tun2Socks binds
            // hev-socks5-tunnel's native methods by class and method name
            // (proguard-rules.pro keeps them), and gomobile's Java bindings
            // and Flutter are reached reflectively. Turning minify on without
            // a real-device pass would break the VPN, so it is a separate,
            // measured change; until then this line only makes sure the rules
            // file is not forgotten.
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

// Flutter's plugin points CMake at an empty project, to make the Android plugin
// download the NDK, unless it sees a CMake build or `flutter build` found the NDK
// installed (so `gradlew` and Android Studio get it); two native builds are refused.
androidComponents {
    finalizeDsl { it.externalNativeBuild.cmake.path = null }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // The Go core: `gomobile bind -target=android -androidapi 26
    // -javapkg=com.arshia.vpn.core -o app/android/app/libs/core.aar ./mobile`
    // in core/ (scripts/build-android.sh).
    implementation(files("libs/core.aar"))
    // ProxyController: the browser sign-in's WebView uses the core's
    // sign-in proxy. The version webview_flutter_android itself uses.
    implementation("androidx.webkit:webkit:1.15.0")
}
