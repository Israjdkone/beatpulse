plugins {
	id("com.android.library")
	id("org.jetbrains.kotlin.android")
}

val godotPluginName = "BeatpulseAndroidVideo"
val pluginOutputDir = rootProject.file("../../addons/beatpulse_android_video/bin")

android {
	namespace = "com.beatpulse.androidvideo"
	compileSdk = 36

	defaultConfig {
		minSdk = 24
		manifestPlaceholders["godotPluginName"] = godotPluginName
		manifestPlaceholders["godotPluginPackageName"] = "com.beatpulse.androidvideo"
		setProperty("archivesBaseName", godotPluginName)
	}

	compileOptions {
		sourceCompatibility = JavaVersion.VERSION_17
		targetCompatibility = JavaVersion.VERSION_17
	}

	kotlin {
		compilerOptions {
			jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
		}
	}
}

dependencies {
	implementation("org.godotengine:godot:4.7.2.stable")
}

tasks.register<Copy>("copyDebugAar") {
	dependsOn("assembleDebug")
	from(layout.buildDirectory.file("outputs/aar/$godotPluginName-debug.aar"))
	into(pluginOutputDir.resolve("debug"))
	rename { "$godotPluginName-debug.aar" }
}

tasks.register<Copy>("copyReleaseAar") {
	dependsOn("assembleRelease")
	from(layout.buildDirectory.file("outputs/aar/$godotPluginName-release.aar"))
	into(pluginOutputDir.resolve("release"))
	rename { "$godotPluginName-release.aar" }
}
