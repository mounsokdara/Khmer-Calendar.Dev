import com.android.build.gradle.internal.api.ApkVariantOutputImpl

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val versionTxt: Map<String, String> = rootProject.projectDir.resolve("../../version.txt")
    .takeIf { it.exists() }
    ?.readLines()
    ?.mapNotNull { line -> line.trim().split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0].trim() to it[1].trim() } }
    ?.toMap()
    ?: emptyMap()

android {
    namespace = "com.mounsokdara.khmercalendar"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.mounsokdara.khmercalendar"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = versionTxt["versionCode"]?.toIntOrNull() ?: flutter.versionCode
        versionName = versionTxt["versionName"]?.takeIf { it.isNotEmpty() } ?: flutter.versionName
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }

    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }
    }

    signingConfigs {
        create("release") {
            val ks = System.getenv("ANDROID_KEYSTORE")
            if (ks != null && file(ks).exists()) {
                storeFile = file(ks)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS") ?: "com.mounsokdara.khmercalendar"
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            val rel = signingConfigs.findByName("release")
            signingConfig = when {
                rel?.storeFile?.exists() == true -> rel
                System.getenv("FDROID_BUILD") != null -> signingConfigs.getByName("debug")
                else -> throw GradleException("Release keystore missing: refusing to sign a release build with the debug key")
            }
        }
    }
}

val abiNames = mapOf("armeabi-v7a" to "Arm32", "arm64-v8a" to "Arm64", "x86_64" to "X64", "x86" to "X86")
val targetPlatformNames = mapOf(
    setOf("android-arm") to "Arm32",
    setOf("android-arm64") to "Arm64",
    setOf("android-x64") to "X64",
    setOf("android-arm", "android-arm64") to "Arm32_64",
    setOf("android-x86", "android-x64") to "X86_X64",
    setOf("android-x86") to "X86",
)
val builtTargets: Set<String>? = (project.findProperty("target-platform") as String?)
    ?.split(',')?.map { it.trim() }?.filter { it.isNotEmpty() }?.toSet()
android.applicationVariants.configureEach {
    val variant = this
    variant.outputs.forEach { output ->
        val abi = output.filters.find { it.filterType == "ABI" }?.identifier
        val type = if (abi != null) abiNames[abi] else (builtTargets?.let { targetPlatformNames[it] } ?: "Universal")
        if (type != null) {
            (output as ApkVariantOutputImpl).versionNameOverride = "${variant.versionName}_$type"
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

configurations.configureEach {
    exclude(group = "com.google.android.gms")
    exclude(group = "com.google.android.play")
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.startup:startup-runtime:1.2.0")
}
