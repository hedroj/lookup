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
    // Plugin sources live in the pub cache (usually C:). Dumping their
    // build/ folders onto D: makes Gradle fail with "different roots"
    // on generateDebugUnitTestConfig. Keep plugins on their own drive.
    if (name == "app") {
        project.layout.buildDirectory.value(newBuildDir.dir(name))
    } else {
        project.layout.buildDirectory.set(project.layout.projectDirectory.dir("build"))
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
