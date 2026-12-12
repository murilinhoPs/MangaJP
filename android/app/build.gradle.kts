plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.murilinhops.mangajp"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.murilinhops.mangajp"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// The full dictionary is gitignored. Bake it before Flutter snapshots assets
// so an emulator or APK build is not the "Dicionário indisponível" case.
val repoRoot = rootProject.projectDir.parentFile
val checkKanjivg = tasks.register<Exec>("checkKanjivg") {
    group = "build"
    description = "Verify assets/dict/kanjivg.sqlite and its manifest before bundling."
    commandLine("python3", repoRoot.resolve("tools/check_kanjivg.py").absolutePath)
}

val ensureJmdict = tasks.register<Exec>("ensureJmdict") {
    group = "build"
    description = "Bake assets/dict/jmdict.sqlite when the full dictionary is missing."
    mustRunAfter(checkKanjivg)
    commandLine("/bin/bash", repoRoot.resolve("tools/ensure_jmdict.sh").absolutePath)
}

val ensureJmnedict = tasks.register<Exec>("ensureJmnedict") {
    group = "build"
    description = "Bake assets/dict/jmnedict.sqlite when the name dictionary is missing."
    mustRunAfter(checkKanjivg)
    commandLine("/bin/bash", repoRoot.resolve("tools/ensure_jmnedict.sh").absolutePath)
}

tasks.configureEach {
    if (name.startsWith("compileFlutterBuild")) {
        dependsOn(checkKanjivg, ensureJmdict, ensureJmnedict)
    }
}
