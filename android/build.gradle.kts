allprojects {
    repositories {
        google()
        mavenCentral()
    }
}
val buildRoot = rootProject.layout.projectDirectory.dir("../build")
rootProject.layout.buildDirectory.set(buildRoot)
subprojects {
    project.layout.buildDirectory.set(buildRoot.dir(project.name))
    project.evaluationDependsOn(":app")
}
tasks.register<Delete>("clean") {
    delete(buildRoot)
}
