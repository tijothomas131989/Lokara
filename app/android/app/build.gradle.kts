plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Phones. Emulators on a computer need LOKARA_ABIS=x86_64 instead.
val abis = providers.environmentVariable("LOKARA_ABIS").orElse("arm64-v8a").map { it.split(",") }

android {
    namespace = "app.lokara.studio"
    compileSdk = 36
    ndkVersion = rootProject.file("../../scripts/ndk_version.txt").readText().trim()

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.lokara.studio"
        minSdk = 29 // heat readings and safe shared storage; see docs/DECISIONS.md
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        ndk {
            abiFilters.clear()
            abiFilters.addAll(abis.get())
        }
    }

    signingConfigs {
        // Test builds share one key, so a new one installs over the old one.
        // CI passes its path; by hand the usual debug key is used.
        System.getenv("LOKARA_DEBUG_KEYSTORE")?.let { path ->
            getByName("debug") {
                storeFile = file(path)
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
        }
    }

    buildTypes {
        release {
            // Stage 0 is installed by hand. A Play key comes with the first release.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        allWarningsAsErrors = true
    }
}

/** Runs cargo, which knows itself what has changed. */
abstract class BuildEngine @Inject constructor(private val processes: ExecOperations) : DefaultTask() {
    @get:Internal abstract val repository: DirectoryProperty
    @get:Input abstract val abis: ListProperty<String>
    @get:Input abstract val mode: Property<String>
    @get:Input abstract val sdk: Property<String>
    @get:OutputDirectory abstract val libraries: DirectoryProperty

    init {
        outputs.upToDateWhen { false }
    }

    @TaskAction
    fun build() {
        processes.exec {
            workingDir(repository)
            environment("ANDROID_HOME", sdk.get())
            commandLine(
                listOf("scripts/build_engine_android.sh", libraries.get().asFile.path, mode.get()) + abis.get(),
            )
        }
    }
}

androidComponents {
    val engineAbis = abis // inside the task, "abis" is the task's own
    onVariants { variant ->
        val name = variant.name.replaceFirstChar(Char::uppercase)
        val task = tasks.register<BuildEngine>("build${name}Engine") {
            repository.set(project.rootProject.projectDir.parentFile.parentFile)
            abis.set(engineAbis)
            mode.set(if (variant.buildType == "debug") "debug" else "release")
            sdk.set(sdkComponents.sdkDirectory.map { it.asFile.path })
        }
        variant.sources.jniLibs?.addGeneratedSourceDirectory(task, BuildEngine::libraries)
    }
}

flutter {
    source = "../.."
}
