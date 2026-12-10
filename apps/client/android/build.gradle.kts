allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}
// screen_protector skips the kotlin-android plugin on AGP 9 (expecting built-in
// Kotlin), but this project keeps android.builtInKotlin=false because other
// plugins still apply KGP. Without this its Kotlin is never compiled and
// GeneratedPluginRegistrant fails with "cannot find symbol ScreenProtectorPlugin".
subprojects {
    if (project.name == "screen_protector") {
        plugins.withId("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
