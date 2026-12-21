import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 发布签名配置从 android/key.properties 读取（该文件不进版本库）。
// 为什么要单独读：key.properties 含口令，绝不能写进 build.gradle 提交上去。
val keystoreProperties = Properties()
val keystoreFile = rootProject.file("key.properties")
if (keystoreFile.exists()) {
    FileInputStream(keystoreFile).use { keystoreProperties.load(it) }
}

// 2.2.7 双包：按 Flutter --target-platform 参数决定只打包对应 ABI 的预编译原生库。
val targetPlatforms = (project.findProperty("target-platform") as String?)
    ?.split(",")?.map { it.trim() }?.filter { it.isNotEmpty() } ?: emptyList()
val keepArm64 = targetPlatforms.isEmpty() || targetPlatforms.any { it == "android-arm64" || it == "android-x64" }
val keepArm32 = targetPlatforms.isEmpty() || targetPlatforms.contains("android-arm")
val keepX64 = targetPlatforms.isEmpty() || targetPlatforms.contains("android-x64")
val abiExcludes = mutableSetOf<String>().apply {
    if (!keepArm64) add("**/arm64-v8a/**")
    if (!keepArm32) add("**/armeabi-v7a/**")
    if (!keepX64) {
        add("**/x86/**")
        add("**/x86_64/**")
    }
}

android {
    namespace = "com.mojing.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        // 包名必须与线上一致，否则老用户无法覆盖升级
        applicationId = "com.mojing.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // 2.2.7 瘦身：每个安装包只保留自身 ABI，排除插件 AAR 与预编译目录中的其他 ABI 原生库
    packaging {
        jniLibs {
            excludes += abiExcludes
        }
    }

    signingConfigs {
        create("release") {
            if (keystoreFile.exists()) {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    // lint 在 release 变体上会跑 lintVitalAnalyzeRelease；AGP 9 + Kotlin 2.x
    // 对 webview_flutter_android 的生成代码会崩（lint 自身 bug），
    // 与本项目代码无关。静态检查我们用 `flutter analyze` 做，故关掉构建期 lint。
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    buildTypes {
        release {
            // 用 v100 密钥签名：线上 APK 证书 SHA-256 为 468b0770…，
            // 换钥匙会导致已装用户无法覆盖升级（必须卸载重装）。
            signingConfig = if (keystoreFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // 2.2.6 起开启 R8 代码压缩、混淆与资源裁剪，显著减小 APK 体积。
            // Flutter 引擎与各插件自带 consumer keep 规则；保留默认优化规则。
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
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
