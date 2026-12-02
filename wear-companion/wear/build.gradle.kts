import java.util.Properties
import java.net.URI
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

val companionProperties = Properties().apply {
    val file = project.file("companion.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val apiURL = providers.gradleProperty("companionApiUrl").orNull
    ?: companionProperties.getProperty("apiBaseUrl", "")
require(apiURL.isEmpty() || (URI(apiURL).let { it.scheme == "https" && it.host != null && it.userInfo == null && it.query == null && it.fragment == null })) {
    "companionApiUrl must be a public HTTPS function URL with no credentials or query."
}

android {
    namespace = "com.pulsetrack.companion"
    compileSdk = 35
    defaultConfig {
        applicationId = "com.pulsetrack.companion"
        minSdk = 30
        targetSdk = 35
        versionCode = 4
        versionName = "0.4-daily-steps"
        buildConfigField("String", "API_BASE_URL", "\"${apiURL.replace("\\", "\\\\").replace("\"", "\\\"")}\"")
    }
    buildFeatures { buildConfig = true }
    sourceSets.getByName("main").java.srcDir("../shared/src/main/kotlin")
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildTypes { release { isMinifyEnabled = false } }
}

kotlin { compilerOptions { jvmTarget.set(JvmTarget.JVM_17) } }

dependencies {
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    implementation("androidx.health:health-services-client:1.0.0")
    implementation("androidx.work:work-runtime-ktx:2.10.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-guava:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.9.0")
}
