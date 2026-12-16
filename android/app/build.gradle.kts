import groovy.json.JsonSlurper
import java.net.URI
import java.security.MessageDigest
import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services") apply false
    id("com.google.firebase.crashlytics") apply false
}

// A store without a prepared Firebase project remains a normal commerce app.
// Registered builds generate these public resources before invoking Gradle.
if (file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

val storeAppName = providers.gradleProperty("APP_NAME")
    .orElse("MobiShop Store")
val storeApplicationId = providers.gradleProperty("APPLICATION_ID")
    .orElse("com.mobishop.mobishop_store_app")
val loginDefines = (project.findProperty("dart-defines") as? String).orEmpty()
    .split(',').filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8).split('=', limit = 2) }
    .filter { it.size == 2 }.associate { it[0] to it[1] }
val loginHost = URI(loginDefines["STORE_URL"] ?: loginDefines["WOOCOMMERCE_BASE_URL"] ?: "https://unconfigured.invalid").host.orEmpty().lowercase()
val facebookAppId = loginDefines["NATIVE_FACEBOOK_APP_ID"].orEmpty()
val facebookClientToken = loginDefines["NATIVE_FACEBOOK_CLIENT_TOKEN"].orEmpty()
require((facebookAppId.isEmpty() && facebookClientToken.isEmpty()) ||
    (facebookAppId.matches(Regex("[1-9][0-9]{0,63}")) && facebookClientToken.matches(Regex("[A-Za-z0-9_-]{16,512}")))) {
    "Native Facebook requires matching public build settings."
}
val loginSuffix = MessageDigest.getInstance("SHA-256").digest(loginHost.toByteArray(Charsets.UTF_8))
    .take(8).joinToString("") { "%02x".format(it.toInt() and 0xff) }
val releaseKeyNames = listOf("CM_KEYSTORE_PATH", "CM_KEYSTORE_PASSWORD", "CM_KEY_ALIAS", "CM_KEY_PASSWORD")
val releaseKeyValues = releaseKeyNames.associateWith { System.getenv(it).orEmpty() }
val hasReleaseKey = releaseKeyValues.values.all { it.isNotEmpty() }
val androidBuildMode = System.getenv("MOBISHOP_ANDROID_BUILD_MODE").orEmpty().ifEmpty { "release" }
require(androidBuildMode in setOf("qa", "release")) {
    "Android build mode must be qa or release."
}
require(hasReleaseKey || releaseKeyValues.values.all { it.isEmpty() }) {
    "Android signing configuration is incomplete. Supply all four CM_KEYSTORE variables."
}
require(System.getenv("MOBISHOP_REQUIRE_RELEASE_SIGNING") != "true" || hasReleaseKey) {
    "A release keystore is required for a store submission build."
}
require(androidBuildMode != "qa" || (!hasReleaseKey && System.getenv("MOBISHOP_REQUIRE_RELEASE_SIGNING") != "true")) {
    "An Android test build must not use a release signing identity."
}
// Normal local debug tasks still work. A release task can use Android's debug
// key only when QA was explicitly selected; missing credentials never downgrade.
gradle.taskGraph.whenReady {
    if (allTasks.any { it.project == project && it.name.contains("Release") }) {
        require(androidBuildMode == "qa" || hasReleaseKey) {
            "A release keystore is required. Use explicit qa mode only for a test build."
        }
    }
}

// Public native startup is scoped to a saved Woo design on this exact host.
// Leave local fixtures, subdirectory installs and other platforms unchanged.
fun nativeHomeOrigin(value: String?): String? {
    val match = Regex("https://([a-zA-Z0-9.-]+)(?::443)?/?").matchEntire(value?.trim() ?: return null)
        ?: return null
    val host = match.groupValues[1].lowercase()
    val parts = host.split('.')
    val label = Regex("[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")
    if (host.length > 253 || parts.size < 2 || parts.any { !it.matches(label) } ||
        parts.last().first() !in 'a'..'z' || parts.last() in setOf("local", "localhost")
    ) return null
    return "https://$host"
}

// Mirror firstHomeCovers58 and homeProductBatchSize58. No extra reads for
// manual selections, filtered collections, large pages or a hidden grid.
fun nativeHomePageSize(design: Map<*, *>): Int {
    val blocks = (design["home"] as? Map<*, *>)?.get("blocks") as? List<*> ?: return 0
    for (block in blocks.filterIsInstance<Map<*, *>>()) {
        if (block["enabled"] != true) continue
        val query = block["catalog_query"] as? Map<*, *> ?: continue
        if (query["kind"] != "products") continue
        if (block["type"] != "product_grid" || query["mode"] != "latest" ||
            query["sort"] != "newest" || query.keys != setOf("kind", "mode", "sort", "limit")
        ) return 0
        val data = block["data"] as? Map<*, *> ?: return 0
        val settings = data["catalog_settings"] as? Map<*, *>
        val initial = query["limit"] as? Int ?: return 0
        if (initial !in 1..100) return 0
        val size = if (settings == null && data["limit"] != "all") initial else {
            val configured = settings?.get("products_per_page")?.toString()?.toIntOrNull() ?: initial
            val cap = when (val limit = data["limit"]) {
                "all" -> 100
                null -> 8
                else -> limit.toString().toIntOrNull() ?: return 0
            }
            minOf(configured, cap)
        }
        return size.takeIf { it in 1..24 } ?: 0
    }
    return 0
}

val nativeStore = nativeHomeOrigin(loginDefines["STORE_URL"])
val savedDesign = runCatching {
    val encoded = loginDefines["APP_DESIGN_BUNDLE"] ?: return@runCatching null
    if (nativeStore == null || loginDefines["STORE_PLATFORM"] != "woocommerce" ||
        loginDefines["CMS_PREVIEW"] == "true" || encoded.length !in 1..2097152
    ) return@runCatching null
    val json = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
    val design = JsonSlurper().parseText(json) as? Map<*, *> ?: return@runCatching null
    design.takeIf {
        it["schema_version"] == 1 && it["platform"] == "woocommerce" &&
            nativeHomeOrigin(it["store_origin"] as? String) == nativeStore
    }
}.getOrNull()
val launchOrigin = if (savedDesign != null) nativeStore.orEmpty() else ""
val launchPageSize = savedDesign?.let { nativeHomePageSize(it) } ?: 0

android {
    namespace = "com.mobishop.mobishop_store_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    if (launchOrigin.isNotEmpty()) {
        sourceSets.configureEach {
            if (name in setOf("release", "debug", "profile")) {
                manifest.srcFile("src/nativeHome/AndroidManifest.xml")
            }
        }
    }

    buildFeatures {
        buildConfig = true
        // AGP 9 disables generated resource values by default. The app name
        // below is supplied through resValue, so this feature must stay on.
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = storeApplicationId.get()
        buildConfigField("String", "HOME_ORIGIN", "\"$launchOrigin\"")
        buildConfigField("int", "HOME_PAGE_SIZE", launchPageSize.toString())
        if (launchOrigin.isNotEmpty()) {
            // Only the saved WooCommerce design's validated root may claim links.
            manifestPlaceholders["mobishopProductHost"] = URI(launchOrigin).host
        }
        manifestPlaceholders["mobishopLoginScheme"] = "mobishop-login-$loginSuffix"
        manifestPlaceholders["facebookAppEnabled"] = facebookAppId.isNotEmpty().toString()
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // flutter_secure_storage 10 uses Android Keystore ciphers available
        // from Android 6.0 (API 23).
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "app_name", storeAppName.get())
        resValue("string", "facebook_app_id", facebookAppId)
        resValue("string", "facebook_client_token", facebookClientToken)
        resValue("string", "facebook_login_protocol_scheme", "fb$facebookAppId")
    }

    signingConfigs {
        val qaKeyPath = System.getenv("MOBISHOP_QA_KEYSTORE_PATH").orEmpty()
        require(androidBuildMode != "qa" || System.getenv("MOBISHOP_REQUIRE_QA_SIGNING") != "true" || qaKeyPath.isNotEmpty()) {
            "A managed test build requires its stable private QA signer."
        }
        if (androidBuildMode == "qa" && qaKeyPath.isNotEmpty()) {
            getByName("debug") {
                storeFile = file(qaKeyPath)
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
        }
        if (hasReleaseKey) {
            create("storeRelease") {
                storeFile = file(releaseKeyValues.getValue("CM_KEYSTORE_PATH"))
                storePassword = releaseKeyValues.getValue("CM_KEYSTORE_PASSWORD")
                keyAlias = releaseKeyValues.getValue("CM_KEY_ALIAS")
                keyPassword = releaseKeyValues.getValue("CM_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                androidBuildMode == "qa" -> signingConfigs.getByName("debug")
                hasReleaseKey -> signingConfigs.getByName("storeRelease")
                else -> null
            }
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
