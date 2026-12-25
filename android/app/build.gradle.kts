plugins { id("com.android.application"); id("org.jetbrains.kotlin.android"); id("org.jetbrains.kotlin.plugin.compose") }
android {
    namespace = "eg.orood.app"; compileSdk = 36
    defaultConfig {
        applicationId = "eg.orood.app"; minSdk = 26; targetSdk = 36
        versionName = "1.3.3"; versionCode = (System.getenv("BUILD_NO") ?: "1").toInt()
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"; buildConfigField("boolean", "MOCK", "false"); manifestPlaceholders["http"] = "false"
    }
    // مفتاح التوقيع مش في المستودع: بييجي وقت البناء بس
    signingConfigs { create("own") { System.getenv("KEY_FILE")?.let { storeFile = file(it); storePassword = System.getenv("KEY_PASS"); keyAlias = "orood"; keyPassword = System.getenv("KEY_PASS") } } }
    // qa = نفس النسخة النهائية بالظبط بس بحساب وهمي، عشان نختبر الكود بعد الضغط
    buildTypes { debug { buildConfigField("boolean", "MOCK", "true"); manifestPlaceholders["http"] = "true" }; release { isMinifyEnabled = true; isShrinkResources = true; proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "rules.pro"); if (System.getenv("KEY_FILE") != null) signingConfig = signingConfigs.getByName("own") }
        create("qa") { initWith(getByName("release")); signingConfig = signingConfigs.getByName("debug"); buildConfigField("boolean", "MOCK", "true"); manifestPlaceholders["http"] = "true"; matchingFallbacks += "release" } }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildFeatures { compose = true; buildConfig = true }
    testOptions { unitTests.isReturnDefaultValues = true; unitTests.all { t -> t.testLogging { showStandardStreams = true; exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL } } }
    lint { checkReleaseBuilds = false; abortOnError = false }
}
kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }
dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.09.00"))
    implementation("androidx.compose.material3:material3"); implementation("androidx.compose.material:material-icons-extended"); implementation("androidx.compose.ui:ui")
    implementation("androidx.activity:activity-compose:1.11.0"); implementation("androidx.core:core-ktx:1.17.0"); implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.4")
    implementation("androidx.work:work-runtime-ktx:2.10.5"); implementation("com.squareup.okhttp3:okhttp:4.12.0"); implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    testImplementation("junit:junit:4.13.2"); testImplementation("org.json:json:20240303")
    androidTestImplementation("androidx.test:runner:1.7.0"); androidTestImplementation("androidx.test.ext:junit:1.3.0"); androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
}
