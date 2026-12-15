package com.fsp.onlytwo

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

internal class AlbumPhotoPicker(
    private val activity: Activity,
    messenger: BinaryMessenger
) {
    companion object {
        const val REQUEST = 104
        private const val MAX_SELECTION = 25
        private const val EDGE = 320
        private const val MAX_BYTES = 24 * 1024
    }

    private val channel = MethodChannel(messenger, "onlytwo/album_picker")
    private val worker = Executors.newSingleThreadExecutor()
    private var multiple = false
    private var pending: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when {
                call.method != "pick" && call.method != "pickMultiple" -> result.notImplemented()
                pending != null -> result.error("busy", "Ya hay una selección abierta.", null)
                else -> {
                    pending = result
                    multiple = call.method == "pickMultiple"
                    try {
                        if (Build.VERSION.SDK_INT >= 33) {
                            try {
                                launch(MediaStore.ACTION_PICK_IMAGES)
                            } catch (_: android.content.ActivityNotFoundException) {
                                launch(Intent.ACTION_OPEN_DOCUMENT)
                            }
                        } else {
                            launch(Intent.ACTION_OPEN_DOCUMENT)
                        }
                    } catch (_: Exception) {
                        pending = null
                        result.error("picker", "No se pudo abrir el selector de fotos.", null)
                    }
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun launch(action: String) {
        val intent = Intent(action).setType("image/*")
        if (action == Intent.ACTION_OPEN_DOCUMENT) {
            intent.addCategory(Intent.CATEGORY_OPENABLE)
            if (multiple) intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        } else if (multiple && Build.VERSION.SDK_INT >= 33) {
            intent.putExtra(
                MediaStore.EXTRA_PICK_IMAGES_MAX,
                minOf(MAX_SELECTION, MediaStore.getPickImagesMaxLimit())
            )
        }
        activity.startActivityForResult(intent, REQUEST)
    }

    fun onResult(resultCode: Int, data: Intent?) {
        val result = pending ?: return
        val many = multiple
        val uris = if (resultCode == Activity.RESULT_OK && data != null) {
            buildList {
                data.clipData?.let { clip ->
                    for (index in 0 until clip.itemCount) add(clip.getItemAt(index).uri)
                }
                if (isEmpty()) data.data?.let { add(it) }
            }.distinct()
        } else {
            emptyList()
        }
        if (uris.isEmpty()) {
            pending = null
            result.success(null)
            return
        }
        if (uris.size > MAX_SELECTION) {
            pending = null
            result.error("selection", "Selecciona un máximo de 25 fotos.", null)
            return
        }
        worker.execute {
            val photos = runCatching {
                val selected = if (many) uris else uris.take(1)
                selected.map { uri -> checkNotNull(encode(uri)) }
            }.getOrNull()
            activity.runOnUiThread {
                if (pending === result) {
                    pending = null
                    if (photos == null) {
                        result.error("image", "No se pudo preparar la selección de fotos.", null)
                    } else {
                        result.success(if (many) photos else photos.first())
                    }
                }
            }
        }
    }

    private fun encode(uri: Uri): ByteArray? {
        val resolver = activity.contentResolver
        var bitmap = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, uri)) { decoder, info, _ ->
                val scale = (EDGE.toDouble() / max(info.size.width, info.size.height)).coerceAtMost(1.0)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSize(
                    (info.size.width * scale).roundToInt().coerceAtLeast(1),
                    (info.size.height * scale).roundToInt().coerceAtLeast(1)
                )
            }
        } else {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
            val options = BitmapFactory.Options()
            while (max(bounds.outWidth, bounds.outHeight) / options.inSampleSize.coerceAtLeast(1) > EDGE * 2) {
                options.inSampleSize = options.inSampleSize.coerceAtLeast(1) * 2
            }
            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
                ?: return null
        }
        try {
            for (edge in intArrayOf(EDGE, 240, 160)) {
                val scale = edge.toDouble() / max(bitmap.width, bitmap.height)
                if (scale < 1) {
                    val reduced = Bitmap.createScaledBitmap(
                        bitmap,
                        (bitmap.width * scale).roundToInt().coerceAtLeast(1),
                        (bitmap.height * scale).roundToInt().coerceAtLeast(1),
                        true
                    )
                    if (reduced !== bitmap) bitmap.recycle()
                    bitmap = reduced
                }
                for (quality in intArrayOf(85, 65, 45, 25)) {
                    val output = ByteArrayOutputStream()
                    if (bitmap.compress(Bitmap.CompressFormat.JPEG, quality, output) &&
                        output.size() <= MAX_BYTES
                    ) return output.toByteArray()
                }
            }
            return null
        } finally {
            bitmap.recycle()
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        pending?.success(null)
        pending = null
        worker.shutdownNow()
    }
}
