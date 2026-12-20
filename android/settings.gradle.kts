pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositories { google(); mavenCentral() }
}
rootProject.name = "BlibloNas"
include(":core")
if (System.getenv("CORE_ONLY") == null) include(":app")
