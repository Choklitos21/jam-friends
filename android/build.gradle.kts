allprojects {
    repositories {
        google()
        mavenCentral()
        exclusiveContent {
            forRepository {
                maven {
                    name = "JitPackKotlinEvents"
                    url = uri("https://jitpack.io")
                }
            }
            filter {
                includeVersion("com.github.stuhlmeier", "kotlin-events", "v2.0")
            }
        }
    }
    afterEvaluate {
        repositories.withType<MavenArtifactRepository>()
            .filter { it.url.host == "jitpack.io" }
            .forEach {
                it.content {
                    includeVersion("com.github.stuhlmeier", "kotlin-events", "v2.0")
                }
            }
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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
