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
// flutter_blue_plus 1.x still compiles against Android 33, but the AndroidX
// libraries the app now uses need 34+. Raise only its compileSdk (this does
// not change which phones it runs on).
subprojects {
    if (project.name == "flutter_blue_plus") {
        project.afterEvaluate {
            val android = project.extensions.findByName("android")
                as? com.android.build.gradle.BaseExtension
            android?.compileSdkVersion(36)
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

// AGP's lintVital pass crashes while parsing some plugin sources (seen with
// image_picker_android). It is a release-time lint check only and does not
// affect the built app, so skip it for plugin modules.
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach {
        enabled = false
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
