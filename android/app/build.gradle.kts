import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
}

// 실시간 지하철 인증키. iOS 앱과 같은 파일(Config/Secrets.xcconfig)의 `SEOUL_API_KEY = 값` 줄을 읽는다.
// 파일이 없으면 빈 값으로 빌드되고, 그때는 공개 샘플 키를 쓴다. 영문·숫자가 아닌 글자가 섞인 값은 넣지 않는다.
val seoulApiKey: String = providers.fileContents(rootProject.layout.projectDirectory.file("../Config/Secrets.xcconfig")).asText
    .map { text ->
        text.lineSequence()
            .firstNotNullOfOrNull { Regex("""^\s*SEOUL_API_KEY\s*=\s*([A-Za-z0-9]{1,64})\s*$""").find(it)?.groupValues?.get(1) }
            ?: ""
    }
    .getOrElse("")

android {
    namespace = "io.github.superrookiee.station"
    // 지금의 Compose가 37.1 이상을 요구한다.
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }

    defaultConfig {
        applicationId = "io.github.superrookiee.station"
        minSdk = 26
        targetSdk = 37
        versionCode = 1
        versionName = "0.1"
        buildConfigField("String", "SEOUL_API_KEY", "\"$seoulApiKey\"")
    }

    sourceSets["main"].assets.srcDir("../../Station/Voice")

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    // 빌드는 JDK 25로 하고, 바이트코드는 17에 맞춘다.
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
    }
}

dependencies {
    implementation(project(":core"))

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.kotlinx.serialization.json)
    debugImplementation(libs.androidx.compose.ui.tooling)

    testImplementation(libs.junit)
}
