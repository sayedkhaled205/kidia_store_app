package com.mobishop.mobishop_store_app

import android.annotation.TargetApi
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Writes the original encoded photo. No gallery read or broad storage access. */
internal class ProductPhotos(private val activity: Activity) {
    companion object {
        const val CREATE_IMAGE = 0x5B11
    }

    private val resolver = activity.applicationContext.contentResolver
    private var pending: Pair<ByteArray, MethodChannel.Result>? = null

    fun save(bytes: ByteArray?, result: MethodChannel.Result) {
        if (bytes == null || bytes.isEmpty() || pending != null) {
            result.error("invalid", null, null)
            return
        }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val mime = bounds.outMimeType.orEmpty()
        val extension = when (mime) {
            "image/jpeg" -> "jpg"
            "image/png" -> "png"
            "image/webp" -> "webp"
            "image/gif" -> "gif"
            "image/heif", "image/heic" -> "heic"
            "image/avif" -> "avif"
            else -> null
        }
        if (extension == null || bounds.outHeight < 1 || bounds.outWidth < 1) {
            result.error("invalid", null, null)
            return
        }
        val name = "Product-${System.currentTimeMillis()}.$extension"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            writeAsync(result) { savePhoto(bytes, name, mime) }
        } else {
            // On older Android let the customer pick the destination.
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mime
                putExtra(Intent.EXTRA_TITLE, name)
            }
            pending = bytes to result
            try {
                activity.startActivityForResult(intent, CREATE_IMAGE)
            } catch (_: Exception) {
                pending = null
                result.error("unavailable", null, null)
            }
        }
    }

    fun complete(resultCode: Int, data: Intent?): Boolean {
        val (bytes, result) = pending ?: return false
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK) result.success(false)
        else if (uri == null || uri.scheme != "content") result.error("invalid", null, null)
        else writeAsync(result) { write(uri, bytes) }
        return true
    }

    private fun writeAsync(result: MethodChannel.Result, action: () -> Unit) {
        thread(name = "product-photo") {
            try {
                action()
                result.success(true)
            } catch (_: Exception) {
                result.error("save_failed", null, null)
            }
        }
    }

    private fun write(uri: Uri, bytes: ByteArray) {
        checkNotNull(resolver.openOutputStream(uri, "w")).use { it.write(bytes) }
    }

    @TargetApi(Build.VERSION_CODES.Q)
    private fun savePhoto(bytes: ByteArray, name: String, mime: String) {
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_PICTURES)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
        try {
            write(uri, bytes)
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            check(resolver.update(uri, values, null, null) == 1)
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }
}
