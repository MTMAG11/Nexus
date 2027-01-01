import java.util.Properties

plugins { id("com.android.application"); id("org.jetbrains.kotlin.plugin.compose") }

val version = Properties().apply { rootProject.file("version.properties").inputStream().use { load(it) } }
// The key a beta is signed with lies outside the repository (scripts/android-app.sh beta). Only that command uses it; every other build has this machine's throwaway key.
val signer = System.getenv("NEXUS_ANDROID_SIGNER")?.let { f -> Properties().apply { File(f).inputStream().use { load(it) } } }

android {
    namespace = "app.nexus.student"
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    defaultConfig {
        applicationId = "app.nexus.student"
        minSdk = 31          // AVIF pictures and widget lists without a service; Swift itself would allow 28
        targetSdk = 36
        versionCode = version.getProperty("code").toInt()
        versionName = version.getProperty("name")
        buildConfigField("String", "GOOGLE", "\"${System.getenv("NEXUS_GOOGLE_ANDROID") ?: ""}\"")      // the app's number in the owner's Google Cloud project (docs/device-ring.md). Empty: Google Drive is on no screen
        buildConfigField("boolean", "GOOGLE_CALENDAR", "${System.getenv("NEXUS_GOOGLE_CALENDAR") == "YES"}")
        testInstrumentationRunner = "app.nexus.student.StoppedClockRunner"
        ndk { abiFilters += "arm64-v8a" }
    }
    signingConfigs { signer?.let { k -> create("beta") { storeFile = File(k.getProperty("file")); storePassword = k.getProperty("password"); keyAlias = "nexus-beta"; keyPassword = k.getProperty("password") } } }
    buildTypes {
        debug { applicationIdSuffix = ".dev"; resValue("string", "package_name", "app.nexus.student.dev") }      // shortcuts must name the package they open
        release { resValue("string", "package_name", "app.nexus.student"); isMinifyEnabled = true; isShrinkResources = true; proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "keep.pro"); signingConfig = signingConfigs.getByName(if (signer != null) "beta" else "debug") }
    }
    buildFeatures { compose = true; buildConfig = true; resValues = true }
    // The pictures are the ones every Nexus has; they are not copied into this folder.
    sourceSets { getByName("main") { res.srcDirs("../../Artwork/type"); assets.srcDirs("../../Shared/Sources/NexusArt/Art", "../../NexusExtension/src/media/pixel", layout.buildDirectory.dir("readers").get().asFile); jniLibs.srcDirs("../build/core") } }
    androidResources { noCompress += listOf("mp4", "avif", "gif") }
    packaging { jniLibs { useLegacyPackaging = false; keepDebugSymbols += "**/*.so" } }     // already stripped by scripts/android-app.sh
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    lint { abortOnError = true; checkReleaseBuilds = false; disable += "GradleDependency" }
}

// The page readers are the extension's own, and the iPhone's: the same files, not copies.
val readers = tasks.register<Sync>("readers") {
    into(layout.buildDirectory.dir("readers/readers")); from("../../NexusMobile/App/Readers") { include("*.js") }
    from("../../NexusExtension/src/core") { for (n in listOf("util", "grades", "gpa", "gradebook", "report", "scope", "assignments", "whatif", "timetable")) include("$n.js") }
    from("../../NexusExtension/src") { include("parser.js", "scanner.js", "shared.js") }
}
tasks.named("preBuild") { dependsOn(readers) }

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.13.1")
    implementation("androidx.work:work-runtime-ktx:2.12.0")
    implementation("androidx.webkit:webkit:1.18.0")
    implementation("androidx.browser:browser:1.10.0")
    implementation("com.google.android.gms:play-services-auth:22.0.0")     // Google's own question for a place in the student's Drive (system/Google.kt). Nothing else of Google's is used
    implementation("com.journeyapps:zxing-android-embedded:4.3.0")      // reads a setup code with the camera, on the phone and without Google's services
    androidTestImplementation(platform("androidx.compose:compose-bom:2026.12.00"))
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test:runner:1.7.0")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
