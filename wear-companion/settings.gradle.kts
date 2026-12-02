pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google(); mavenCentral()
        // Only this pinned ADB artifact may resolve from JitPack.
        exclusiveContent {
            forRepository { maven { url = uri("https://jitpack.io") } }
            filter { includeModule("com.github.osservatorionessuno", "libadb-android-bc") }
        }
    }
}
rootProject.name = "PulseTrackCompanion"
include(":wear")
include(":phone")
