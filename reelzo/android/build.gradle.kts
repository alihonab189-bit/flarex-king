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

// Some plugins (file_picker 8.x) still declare compileSdk 34 while
// flutter_plugin_android_lifecycle 2.0.35 needs 36 — force every Android
// library subproject up to the app's compileSdk so AAR metadata checks pass.
// (Registered BEFORE evaluationDependsOn forces :app to evaluate.)
subprojects {
    afterEvaluate {
        if (project.name != "app" && project.name != "flutter") {
            val androidExt = extensions.findByName("android")
            if (androidExt is com.android.build.gradle.LibraryExtension) {
                androidExt.compileSdk = 36
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
