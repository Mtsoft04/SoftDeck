import java.util.Properties

plugins {
    alias(libs.plugins.android.app)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
}

val releaseVersion = Properties().apply {
    rootProject.file("../../Config/Version.xcconfig").inputStream().use(::load)
}

val localSigningFile = providers.environmentVariable("SOFTDECK_ANDROID_SIGNING_PROPERTIES").orNull
    ?.let(::file) ?: rootProject.file("../../Config/AndroidSigning.local.properties")
val localSigning = Properties().apply {
    if (localSigningFile.isFile) localSigningFile.inputStream().use(::load)
}
val releaseCredentials = listOf(
    "SOFTDECK_ANDROID_KEYSTORE", "SOFTDECK_ANDROID_STORE_PASSWORD",
    "SOFTDECK_ANDROID_KEY_ALIAS", "SOFTDECK_ANDROID_KEY_PASSWORD",
).associateWith { providers.environmentVariable(it).orNull ?: localSigning.getProperty(it) }
require((!localSigningFile.exists() && releaseCredentials.values.all { it == null }) ||
    releaseCredentials.values.all { !it.isNullOrBlank() }) {
    "Configure all four Android signing values or remove the local signing file for unsigned Release outputs."
}
require(!providers.environmentVariable("SOFTDECK_ANDROID_SIGNING_PROPERTIES").isPresent || localSigningFile.isFile) {
    "The configured Android signing properties file is missing."
}

android {
    namespace = "com.softmanh.softdeck"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.softmanh.softdeck"
        minSdk = 26
        targetSdk = 36
        versionCode = releaseVersion.getProperty("CURRENT_PROJECT_VERSION").toInt()
        versionName = releaseVersion.getProperty("MARKETING_VERSION")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    buildFeatures { compose = true }
    if (releaseCredentials.values.all { it != null }) {
        signingConfigs.create("providedRelease") {
            storeFile = file(requireNotNull(releaseCredentials["SOFTDECK_ANDROID_KEYSTORE"]))
            storePassword = releaseCredentials["SOFTDECK_ANDROID_STORE_PASSWORD"]
            keyAlias = releaseCredentials["SOFTDECK_ANDROID_KEY_ALIAS"]
            keyPassword = releaseCredentials["SOFTDECK_ANDROID_KEY_PASSWORD"]
        }
        buildTypes.getByName("release").signingConfig = signingConfigs.getByName("providedRelease")
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildTypes {
        getByName("release") {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
        getByName("debug") {
            applicationIdSuffix = ".debug"
        }
        create("staging") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".staging"
            versionNameSuffix = "-staging"
        }
    }
}

ksp { arg("room.schemaLocation", "$projectDir/schemas") }

dependencies {
    implementation(project(":core"))
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.material)
    implementation(libs.activity.compose)
    implementation(libs.lifecycle.compose)
    implementation(libs.lifecycle.viewmodel)
    implementation(libs.navigation.compose)
    implementation(libs.room.runtime)
    implementation(libs.coroutines.android)
    implementation(libs.serialization.json)
    implementation(libs.conscrypt)
    implementation(libs.okhttp)
    implementation(libs.camera.camera2)
    implementation(libs.camera.lifecycle)
    implementation(libs.camera.view)
    implementation(libs.barcode)
    ksp(libs.room.compiler)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test)
    androidTestImplementation(libs.test.runner)
    androidTestImplementation(libs.test.ext)
    androidTestImplementation(libs.test.espresso)
    debugImplementation(libs.compose.ui.manifest)
}

val releaseRuntime = providers.provider { configurations.getByName("releaseRuntimeClasspath") }
val runtimeCoordinates = layout.buildDirectory.file("reports/release-runtime-coordinates.txt")
tasks.register("writeReleaseRuntimeCoordinates") {
    description = "Write the resolved Maven coordinates used on the Android Release runtime classpath."
    inputs.files(releaseRuntime)
    outputs.file(runtimeCoordinates)
    doLast {
        val coordinates = releaseRuntime.get().incoming.resolutionResult.allComponents
            .mapNotNull { component -> component.id as? org.gradle.api.artifacts.component.ModuleComponentIdentifier }
            .map { component -> "${component.group}:${component.module}:${component.version}" }
            .distinct()
            .sorted()
        runtimeCoordinates.get().asFile.apply {
            parentFile.mkdirs()
            writeText(coordinates.joinToString(separator = "\n", postfix = "\n"))
        }
    }
}
