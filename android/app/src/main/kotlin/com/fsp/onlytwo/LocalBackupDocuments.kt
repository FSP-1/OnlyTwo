package com.fsp.onlytwo

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.concurrent.Executors

internal class LocalBackupDocuments(
    private val activity: Activity,
    messenger: BinaryMessenger
) {
    companion object {
        const val REQUEST = 105
        private const val MAX_BYTES = 16 * 1024 * 1024
    }

    private data class Operation(val result: MethodChannel.Result, val contents: ByteArray?)

    private val channel = MethodChannel(messenger, "onlytwo/backup_documents")
    private val worker = Executors.newSingleThreadExecutor()
    private var pending: Operation? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> launch(Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"), result)
                "save" -> {
                    val contents = call.argument<ByteArray>("contents")
                    val name = call.argument<String>("name")
                    if (contents == null || contents.isEmpty() || contents.size > MAX_BYTES || name.isNullOrBlank()) {
                        result.error("size", "El archivo supera el límite o no tiene contenido.", null)
                    } else {
                        val mime = when {
                            name.endsWith(".pdf") -> "application/pdf"
                            name.endsWith(".json") -> "application/json"
                            else -> "application/octet-stream"
                        }
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .setType(mime)
                            .putExtra(Intent.EXTRA_TITLE, name)
                        launch(intent, result, contents)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun launch(intent: Intent, result: MethodChannel.Result, contents: ByteArray? = null) {
        if (pending != null) {
            result.error("busy", "Ya hay una operación con archivos abierta.", null)
            return
        }
        pending = Operation(result, contents)
        try {
            intent.addCategory(Intent.CATEGORY_OPENABLE)
            intent.putExtra(Intent.EXTRA_LOCAL_ONLY, true)
            activity.startActivityForResult(intent, REQUEST)
        } catch (_: Exception) {
            pending = null
            result.error("picker", "No se pudo abrir el selector de archivos.", null)
        }
    }

    fun onResult(resultCode: Int, data: Intent?) {
        val operation = pending ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending = null
            operation.result.success(null)
            return
        }
        worker.execute {
            val result = runCatching {
                val contents = operation.contents
                if (contents == null) {
                    read(uri)
                } else {
                    val output = activity.contentResolver.openOutputStream(uri, "wt")
                        ?: throw IOException("Missing output stream")
                    output.use { it.write(contents) }
                    true
                }
            }
            activity.runOnUiThread {
                if (pending === operation) {
                    pending = null
                    result.fold(operation.result::success) { error ->
                        val message = if (error is FileTooLarge) {
                            "El archivo supera el límite de 16 MiB."
                        } else {
                            "No se pudo leer o guardar el archivo."
                        }
                        operation.result.error("file", message, null)
                    }
                }
            }
        }
    }

    private fun read(uri: Uri): ByteArray {
        val source = activity.contentResolver.openInputStream(uri)
            ?: throw IOException("Missing input stream")
        return source.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                if (output.size() + count > MAX_BYTES) throw FileTooLarge()
                output.write(buffer, 0, count)
            }
            output.toByteArray()
        }
    }

    private class FileTooLarge : IOException()

    fun close() {
        channel.setMethodCallHandler(null)
        pending?.result?.success(null)
        pending = null
        worker.shutdownNow()
    }
}
