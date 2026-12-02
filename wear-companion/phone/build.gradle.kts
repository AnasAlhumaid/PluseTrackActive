import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.pulsetrack.phone"
    compileSdk = 36
    defaultConfig {
        // Data Layer requires the SAME application ID and signing key on both devices.
        applicationId = "com.pulsetrack.companion"
        minSdk = 30
        targetSdk = 35
        versionCode = 6
        versionName = "0.4-daily-steps"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    sourceSets.getByName("main").java.srcDir("../shared/src/main/kotlin")
    buildFeatures { buildConfig = true }
    sourceSets.getByName("debug").assets.srcDir(layout.buildDirectory.dir("generated/watch-apk/debug"))
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
kotlin { compilerOptions { jvmTarget.set(JvmTarget.JVM_17) } }

// Embed the watch APK produced by THIS build, not a manually copied/downloaded file.
val bundleDebugWatch by tasks.registering(Copy::class) {
    dependsOn(":wear:assembleDebug")
    from(project(":wear").layout.buildDirectory.file("outputs/apk/debug/wear-debug.apk"))
    into(layout.buildDirectory.dir("generated/watch-apk/debug"))
    rename { "pulsetrack-watch.apk" }
}
tasks.matching { it.name == "preDebugBuild" }.configureEach { dependsOn(bundleDebugWatch) }

dependencies {
    // Debug-only. Tag 3.2.0 resolves to upstream commit 05edcc2858f540309b8fc065006aa531850daaf3.
    debugImplementation("com.github.osservatorionessuno:libadb-android-bc:3.2.0")
    debugImplementation("org.bouncycastle:bcpkix-jdk15to18:1.84")
    implementation("androidx.activity:activity:1.9.0")
    implementation("androidx.fragment:fragment:1.8.5")
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("androidx.work:work-runtime-ktx:2.10.1")
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.9.0")
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:core:1.6.1")
}
