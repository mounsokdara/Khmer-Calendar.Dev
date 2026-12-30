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

    flavorDimensions += "channel"
    productFlavors {
        create("github") { dimension = "channel" }
        create("fdroid") { dimension = "channel" }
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

val abiCodes = mapOf("armeabi-v7a" to 1, "arm64-v8a" to 2, "x86_64" to 3)
val archLabels = mapOf("armeabi-v7a" to "armeabi", "arm64-v8a" to "arm64", "x86_64" to "x86_64", "x86" to "x86")
val targetLabels = mapOf(
    setOf("android-arm") to "armeabi",
    setOf("android-arm64") to "arm64",
    setOf("android-x64") to "x86_64",
    setOf("android-arm", "android-arm64") to "arm32_64",
    setOf("android-x86", "android-x64") to "x86_x64",
    setOf("android-x86") to "x86",
)
val builtTargets: Set<String>? = (project.findProperty("target-platform") as String?)
    ?.split(',')?.map { it.trim() }?.filter { it.isNotEmpty() }?.toSet()
android.applicationVariants.configureEach {
    val variant = this
    variant.outputs.forEach { output ->
        val out = output as ApkVariantOutputImpl
        val abi = output.filters.find { it.filterType == "ABI" }?.identifier
        if (variant.flavorName == "fdroid") {
            abiCodes[abi]?.let { out.versionCodeOverride = variant.versionCode * 10 + it }
        }
        if (variant.flavorName == "github") {
            val label = if (abi != null) archLabels[abi] else (builtTargets?.let { targetLabels[it] } ?: "universal")
            if (label != null) out.versionNameOverride = "V${variant.versionName}_$label-b_Github+pf_Android"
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
