import java.util.Properties

plugins { id("com.android.application"); id("org.jetbrains.kotlin.plugin.compose") }

val version = Properties().apply { rootProject.file("version.properties").inputStream().use { load(it) } }

android {
    namespace = "app.nexus.student"
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    defaultConfig {
        applicationId = "app.nexus.student"
        minSdk = 31          // AVIF pictures and widget lists without a service; Swift itself would allow 28
        targetSdk = 36
        versionCode = version.getProperty("code").toInt()
        versionName = version.getProperty("name")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        ndk { abiFilters += "arm64-v8a" }
    }
    buildTypes {
        debug { applicationIdSuffix = ".dev"; resValue("string", "package_name", "app.nexus.student.dev") }      // shortcuts must name the package they open
        release { resValue("string", "package_name", "app.nexus.student"); isMinifyEnabled = true; isShrinkResources = true; proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "keep.pro"); signingConfig = signingConfigs.getByName("debug") }   // an alpha for one's own devices; a store build is signed by its owner
    }
    buildFeatures { compose = true; buildConfig = true; resValues = true }
    // The pictures are the ones every Nexus has; they are not copied into this folder.
    sourceSets { getByName("main") { assets.srcDirs("../../Shared/Sources/NexusArt/Art", "../../NexusExtension/src/media/pixel"); jniLibs.srcDirs("../build/core") } }
    androidResources { noCompress += listOf("mp4", "avif", "gif") }
    packaging { jniLibs { useLegacyPackaging = false; keepDebugSymbols += "**/*.so" } }     // already stripped by scripts/android-app.sh
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    lint { abortOnError = true; checkReleaseBuilds = false; disable += "GradleDependency" }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.13.1")
    implementation("androidx.work:work-runtime-ktx:2.12.0")
    androidTestImplementation(platform("androidx.compose:compose-bom:2026.12.00"))
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test:runner:1.7.0")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
