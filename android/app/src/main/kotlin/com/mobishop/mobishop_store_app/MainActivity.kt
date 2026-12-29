package com.mobishop.mobishop_store_app

import android.app.ActivityManager
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import org.json.JSONTokener
import java.io.ByteArrayOutputStream
import java.net.CookieHandler
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.CompletableFuture

// The loader starts its worker once per process. No engine, Dart isolate,
// customer session or request is created here. Background services and
// devices that do not yet report foreground state use the Activity fallback.
class KidiaLaunchProvider : ContentProvider() {
    override fun onCreate(): Boolean {
        val app = context?.applicationContext ?: return false
        val process = ActivityManager.RunningAppProcessInfo()
        val foreground = runCatching {
            ActivityManager.getMyMemoryState(process)
            process.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
        }.getOrDefault(false)
        if (foreground) FlutterInjector.instance().flutterLoader().startInitialization(app)
        return true
    }

    // This private component exposes no data or operations.
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
                       selectionArgs: Array<out String>?, sortOrder: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?,
                        selectionArgs: Array<out String>?): Int = 0
}

class MainActivity : FlutterActivity() {
    private val isKidia: Boolean get() =
        packageName == KIDIA_PACKAGE || packageName == "$KIDIA_PACKAGE.qa" ||
            packageName == KIDIA_NEW_PACKAGE || packageName == "$KIDIA_NEW_PACKAGE.qa"

    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(newBase)
        if (isKidia) {
            // Overlap the release library load with Android window setup.
            // FlutterActivity still owns the engine, routes and plugin setup.
            // No Dart code or network request starts from this hook.
            FlutterInjector.instance().flutterLoader().startInitialization(newBase.applicationContext)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        if (isKidia && savedInstanceState == null
        ) {
            // Only the Kidia HTTPS origin receives this manifest overlay.
            runCatching {
                val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
                if (info.metaData?.getBoolean("app.woomobile.kidia.PRELOAD_HOME_CARDS") == true) {
                    val link = intent?.data
                    if (link == null && (intent?.action == null || intent?.action == Intent.ACTION_MAIN)) {
                        LaunchCards.start(app = applicationContext)
                    } else if (link != null && intent?.action == Intent.ACTION_VIEW &&
                        link.scheme == "https" && link.encodedAuthority in setOf("kidiastore.com", "kidiastore.com:443")) {
                        // Only a numeric product ID can select a different public read.
                        val match = Regex("/app/product/([1-9][0-9]{0,18})/?").matchEntire(link.encodedPath.orEmpty())
                        match?.groupValues?.get(1)?.toLongOrNull()?.let { LaunchCards.start(it) }
                    }
                }
            }
        }
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            isKidia && savedInstanceState == null && renderMode == RenderMode.surface
        ) {
            // FlutterActivity already defers the first surface draw until Flutter
            // has painted. Reveal that frame as soon as Android hands off the
            // splash. Removal can restore the previous system bar appearance.
            splashScreen.setOnExitAnimationListener { splash ->
                splash.remove()
                updateSystemUiOverlays()
            }
        }
    }

    private val productPhotos by lazy { ProductPhotos(this) }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == ProductPhotos.CREATE_IMAGE && productPhotos.complete(resultCode, data)) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        StoreUpdateCheck.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.woomobile/product_photos")
            .setMethodCallHandler { call, result ->
                if (call.method == "save") productPhotos.save(call.arguments as? ByteArray, result)
                else result.notImplemented()
            }
        if (isKidia) {
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.woomobile.kidia/home_cards")
                .setMethodCallHandler { call, result ->
                    when (call.method) {
                        "take" -> LaunchCards.take(null, result)
                        "takeCover" -> LaunchCards.takeCover(call.arguments as? String, result)
                        "takeProduct" -> {
                            val id = (call.arguments as? Number)?.toLong()
                            if (id != null && id > 0) LaunchCards.take(id, result) else result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
        }
    }
}

private const val KIDIA_NEW_PACKAGE = "com.kidiastore.app"
private const val KIDIA_PACKAGE = "app.woomobile.store.s6990b322e39646bba188a1e472b6bf64"

// No endpoint or credentials can be supplied by a deep link or Dart caller.
// State lives on the main thread. The worker never holds an Activity.
private object LaunchCards {
    private const val PRODUCTS = "https://kidiastore.com/wp-json/wc/store/v1/products"
    private const val ENDPOINT = PRODUCTS +
        "?page=1&per_page=12&orderby=date&order=desc" +
        "&_fields=id%2Cname%2Cprices%2Cimages%2Cis_in_stock%2Caverage_rating%2Creview_count%2Cbrands%2Cextensions"
    private const val MAX_BYTES = 512 * 1024
    private const val LIFETIME_MS = 5000L
    private val main = Handler(Looper.getMainLooper())
    private var started = false
    private var expires = 0L
    private var pending: CompletableFuture<Map<String, Any>?>? = null

    private var productId: Long? = null
    private val availableCovers = mutableSetOf<String>()

    fun start(id: Long? = null, app: Context? = null) {
        if (started) return
        started = true
        productId = id
        val deadline = SystemClock.elapsedRealtime() + LIFETIME_MS
        expires = deadline
        pending = CompletableFuture.supplyAsync {
            // Let Android schedule the normal Flutter preference-file load
            // during engine setup. Do not read keys, wait for data or write.
            if (app != null && id == null) {
                runCatching { app.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE) }
            }
            // Only a missing cache directory proves there are no persisted photos.
            // Probe it on the worker, never on the Activity thread. An unknown
            // state keeps the normal disk-first behaviour.
            val firstRun = app != null && id == null && runCatching {
                val dir = app.cacheDir
                dir.isDirectory && dir.canRead() &&
                    dir.list()?.contains("libCachedImageData") == false
            }.getOrDefault(false)
            val data = runCatching { fetch(deadline, id) }.getOrNull()
            if (firstRun && data != null) data + ("emptyCoverCache" to true) else data
        }
        main.postDelayed({
            pending = null
            availableCovers.clear()
        }, LIFETIME_MS)
    }

    fun take(id: Long?, result: MethodChannel.Result) {
        if (id != productId) return result.success(null)
        val request = pending
        pending = null
        if (request == null || SystemClock.elapsedRealtime() >= expires) {
            result.success(null)
            return
        }
        request.whenComplete { value, _ ->
            main.post {
                val packet = value?.takeIf { SystemClock.elapsedRealtime() < expires }
                if (id == null) {
                    val keys = packet?.get("coverUrls") as? List<*>
                    keys?.forEach { if (it is String) availableCovers.add(it) }
                }
                result.success(packet)
            }
        }
    }

    // The image loader opts in only on a real miss. A Dart argument can
    // consume an exact advertised key once, never select a new destination.
    fun takeCover(url: String?, result: MethodChannel.Result) {
        val now = SystemClock.elapsedRealtime()
        if (url == null || url.length > 2048 || now >= expires || !availableCovers.remove(url)) {
            return result.success(null)
        }
        val deadline = minOf(expires, now + 1600L)
        val task = CompletableFuture.supplyAsync {
            runCatching { LaunchCovers.fetch(url, deadline) }.getOrNull()
        }
        // Bound the join even if DNS outlives the socket timeout.
        val timeout = Runnable { task.complete(null) }
        main.postDelayed(timeout, deadline - now)
        task.whenComplete { value, _ ->
            main.post {
                main.removeCallbacks(timeout)
                val received = SystemClock.elapsedRealtime()
                result.success(if (received < deadline) value?.payload(received) else null)
            }
        }
    }

    private fun fetch(deadline: Long, id: Long?): Map<String, Any>? {
        // Avoid any process-wide cookie jar. Never change the default handler.
        if (CookieHandler.getDefault() != null) return null
        val endpoint = if (id == null) ENDPOINT else "$PRODUCTS/$id"
        val connection = URL(endpoint).openConnection() as HttpURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.connectTimeout = 3000
            connection.readTimeout = 3000
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("X-MobiShop-Channel", "mobile")
            connection.setRequestProperty("Cache-Control", "no-cache, no-store, must-revalidate")
            connection.setRequestProperty("Pragma", "no-cache")
            if (connection.responseCode != 200 ||
                connection.contentType?.substringBefore(';')?.trim() != "application/json" ||
                connection.contentLength > MAX_BYTES
            ) return null
            val body = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            connection.inputStream.use { input ->
                while (true) {
                    if (SystemClock.elapsedRealtime() >= deadline) return null
                    val count = input.read(buffer)
                    if (count < 0) break
                    if (body.size() + count > MAX_BYTES) return null
                    body.write(buffer, 0, count)
                }
            }
            if (id != null) return mapOf("uri" to endpoint, "body" to body.toByteArray())
            val bytes = body.toByteArray()
            val urls = runCatching { LaunchCovers.select(bytes) }.getOrDefault(emptyList())
            return mapOf(
                "coverUrls" to urls,
                "elapsedMs" to (SystemClock.elapsedRealtime() - (deadline - LIFETIME_MS)),
                "uri" to ENDPOINT,
                "body" to bytes,
                "total" to (connection.getHeaderField("X-WP-Total") ?: return null),
                "pages" to (connection.getHeaderField("X-WP-TotalPages") ?: return null),
            )
        } finally {
            connection.disconnect()
        }
    }
}

// Only compact covers supplied by the live Home response are eligible.
// No extra network work during list or product delivery. A later GET can
// reuse Android's HTTPS pool after the list stream has been fully consumed.
private object LaunchCovers {
    private const val UPLOADS = "https://kidiastore.com/wp-content/uploads/"
    private const val MAX_BYTES = 192 * 1024
    private val descriptor = Regex("""(\S+)\s+([0-9]+)w""")
    private val escapedAscii = Regex("""%(?![89A-Fa-f][0-9A-Fa-f])""")
    private val segment = Regex("""[\p{L}\p{N}_-][\p{L}\p{N}_.-]*""")
    private val formats = setOf("jpg", "jpeg", "png", "webp")

    fun select(body: ByteArray): List<String> {
        // Parse just the first two products, not the rest of the gallery feed.
        val json = JSONTokener(String(body, Charsets.UTF_8))
        if (json.nextClean() != '[') return emptyList()
        val urls = mutableSetOf<String>()
        for (i in 0..1) {
            val product = json.nextValue() as? JSONObject ?: break
            val image = product.optJSONArray("images")?.optJSONObject(0)
            if (image != null && image.optString("src").startsWith(UPLOADS)) {
                compact(image.optString("srcset"))?.let { urls.add(it) }
            }
            if (i == 1 || json.nextClean() != ',') break
        }
        return urls.toList()
    }

    private fun compact(srcset: String): String? {
        if (srcset.length > 32768) return null
        // Mirror CatalogImageModel's first smallest HTTPS width in [768,1440).
        var best = 1440
        var url = ""
        for (candidate in srcset.splitToSequence(',')) {
            val match = descriptor.matchEntire(candidate.trim()) ?: continue
            val width = match.groupValues[2].toIntOrNull() ?: continue
            val item = match.groupValues[1]
            if (width in 768 until best && item.startsWith("https://")) {
                best = width
                url = item
            }
        }
        if (!url.startsWith(UPLOADS) || url.length > 2048) return null
        val path = url.substring(UPLOADS.length)
        // Accept UTF-8 names, but never encoded separators, nested escapes,
        // credentials, query strings, fragments, ports or traversal segments.
        if (escapedAscii.containsMatchIn(path)) return null
        val decoded = Uri.decode(path)
        if (decoded.split('/').any { !segment.matches(it) } ||
            decoded.substringAfterLast('.', "").lowercase() !in formats
        ) return null
        return (UPLOADS + Uri.encode(decoded, "/")).takeIf { it.length <= 2048 }
    }

    class Cover(private val body: ByteArray, private val validUntil: Long) {
        fun payload(now: Long): Map<String, Any>? =
            if (validUntil > now) mapOf("body" to body, "ttlMs" to validUntil - now) else null
    }

    private fun lifetime(connection: HttpURLConnection): Long {
        val headers = connection.headerFields
        fun values(name: String) = headers.entries
            .filter { name.equals(it.key, ignoreCase = true) }.flatMap { it.value }
        val directives = values("Cache-Control").flatMap { it.split(',') }.map { it.trim().lowercase() }
        if (values("Set-Cookie").isNotEmpty() || values("Set-Cookie2").isNotEmpty() ||
            directives.any { it.substringBefore('=').trim() in setOf("no-store", "no-cache", "private") } ||
            values("Pragma").any { it.contains("no-cache", ignoreCase = true) } ||
            values("Vary").any { value ->
                value.split(',').any { it.trim().lowercase() in setOf("*", "cookie", "authorization") }
            }
        ) return 0L
        fun seconds(raw: String): Long? =
            raw.trim().takeIf { it.length in 1..12 && it.all { c -> c in '0'..'9' } }?.toLong()
        val ages = values("Age")
        val age = if (ages.isEmpty()) 0L else seconds(ages.singleOrNull() ?: return 0L) ?: return 0L
        val limits = directives.filter { it.substringBefore('=').trim() == "max-age" }
        val now = System.currentTimeMillis()
        val date = connection.date.takeIf { it > 0L } ?: now
        val lifetime = when {
            limits.isNotEmpty() -> {
                val raw = limits.singleOrNull()?.substringAfter('=', "")?.trim() ?: return 0L
                (seconds(raw.removeSurrounding("\"")) ?: return 0L) * 1000L
            }
            values("Expires").isNotEmpty() -> connection.expiration - date
            else -> 300_000L
        }
        return (lifetime - maxOf(age * 1000L, now - date)).coerceIn(0L, 3_600_000L)
    }

    fun fetch(url: String, deadline: Long): Cover? {
        val remaining = deadline - SystemClock.elapsedRealtime()
        if (remaining <= 0 || CookieHandler.getDefault() != null) return null
        val connection = URL(url).openConnection() as HttpURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.connectTimeout = remaining.toInt()
            connection.readTimeout = remaining.toInt()
            connection.setRequestProperty("Accept", "image/jpeg,image/webp,image/png")
            connection.setRequestProperty("Accept-Encoding", "identity")
            if (connection.responseCode != 200 || connection.contentLength > MAX_BYTES ||
                (connection.contentEncoding ?: "identity") != "identity"
            ) return null
            val type = connection.contentType?.substringBefore(';')?.trim()?.lowercase() ?: return null
            if (type !in setOf("image/jpeg", "image/png", "image/webp")) return null
            val ttl = lifetime(connection)
            if (ttl <= 0L) return null
            val validUntil = SystemClock.elapsedRealtime() + ttl
            val body = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            connection.inputStream.use { input ->
                while (true) {
                    if (SystemClock.elapsedRealtime() >= deadline) return null
                    val count = input.read(buffer)
                    if (count < 0) break
                    if (body.size() + count > MAX_BYTES) return null
                    body.write(buffer, 0, count)
                }
            }
            if (connection.contentLength >= 0 && connection.contentLength != body.size()) return null
            val bytes = body.toByteArray()
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outMimeType != type || bounds.outWidth !in 768..1439 || bounds.outHeight !in 1..4096) {
                return null
            }
            return Cover(bytes, validUntil)
        } finally {
            connection.disconnect()
        }
    }
}
