package com.docsyaar.docs_yaar

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val files = Executors.newSingleThreadExecutor()
    private val types = mapOf(
        "pdf" to "application/pdf",
        "docx" to "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "xlsx" to "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "pptx" to "application/vnd.openxmlformats-officedocument.presentationml.presentation"
    )
    private var incoming: Uri? = null
    private lateinit var bridge: MethodChannel

    @Suppress("DEPRECATION")
    private fun receive(request: Intent) {
        val uri = when (request.action) {
            Intent.ACTION_VIEW -> request.data
            Intent.ACTION_SEND -> request.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                ?: request.clipData?.let { if (it.itemCount == 1) it.getItemAt(0).uri else null }
            else -> null
        }
        if (uri?.scheme == "content") incoming = uri
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receive(intent)
        if (incoming != null) bridge.invokeMethod("incoming", null)
    }

    private var pending: MethodChannel.Result? = null
    private var output: ByteArray? = null
    private var source: String? = null
    private val openCode = 6101
    private val pictureCode = 6103
    private val copyCode = 6102

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        receive(intent)
        bridge = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "docsyaar/storage")
        bridge.setMethodCallHandler { call, result ->
                when {
                    call.method == "takeIncoming" -> {
                        result.success(incoming?.toString())
                        incoming = null
                    }
                    call.method == "draftDirectory" -> result.success(noBackupFilesDir.absolutePath)
                    call.method == "library" -> result.success(getSharedPreferences("library", MODE_PRIVATE).getString("data", null))
                    call.method == "updateLibrary" -> {
                        val json = call.arguments as String
                        files.execute {
                            val prefs = getSharedPreferences("library", MODE_PRIVATE)
                            val previous = prefs.getString("data", null)
                            val saved = prefs.edit().putString("data", json).commit()
                            if (saved && previous != null) {
                                runCatching {
                                    for (link in links(previous) - links(json)) {
                                        runCatching {
                                            contentResolver.releasePersistableUriPermission(
                                                Uri.parse(link), Intent.FLAG_GRANT_READ_URI_PERMISSION
                                            )
                                        }
                                    }
                                }
                            }
                            runOnUiThread {
                                if (saved) result.success(null)
                                else result.error("storage", "Could not save recent files.", null)
                            }
                        }
                    }
                    call.method == "reopen" -> {
                        val uri = Uri.parse(call.arguments as String)
                        files.execute {
                            try {
                                if (uri.scheme != "content") throw IOException()
                                val doc = openWithGrant(uri)
                                runOnUiThread { result.success(doc) }
                            } catch (_: Exception) {
                                runOnUiThread { result.error("unavailable", "Cannot open this file. Check the format, 8 MiB limit or select it again.", null) }
                            }
                        }
                    }
                    pending != null -> result.error("busy", "Finish the current file request first.", null)
                    call.method == "picture" -> {
                        launch(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "image/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/png", "image/jpeg"))
                            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                        }, pictureCode, result)
                    }
                    call.method == "pick" -> {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, types.values.toTypedArray())
                            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                        }
                        launch(intent, openCode, result)
                    }
                    call.method == "saveCopy" -> {
                        val ext = call.argument<String>("type")
                        val mime = types[ext]
                        val bytes = call.argument<ByteArray>("bytes")
                        if (mime == null || bytes == null || bytes.isEmpty() || bytes.size > 8388608) {
                            result.error("invalid", "Invalid document or copy exceeds 8 MiB.", null)
                        } else {
                            output = bytes
                            source = call.argument<String>("source")
                            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = mime
                                putExtra(Intent.EXTRA_TITLE, "DocsYaar-copy.$ext")
                                putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                            }
                            launch(intent, copyCode, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun launch(intent: Intent, code: Int, result: MethodChannel.Result) {
        pending = result
        try {
            startActivityForResult(intent, code)
        } catch (_: Exception) {
            pending = null
            output = null
            source = null
            result.error("picker", "Android could not open the document picker.", null)
        }
    }

    private fun links(json: String): Set<String> {
        val items = org.json.JSONObject(json).getJSONArray("items")
        return (0 until items.length()).mapNotNull { index ->
            val item = items.getJSONObject(index)
            if (item.isNull("source")) null else item.getString("source")
        }.toSet()
    }

    private fun openWithGrant(uri: Uri): Map<String, Any> {
        val doc = readDocument(uri)
        try {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: SecurityException) {
            // Shares can be temporary. Let the user browse again when access expires.
        }
        return doc
    }

    private fun readDocument(uri: Uri): Map<String, Any> {
        val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
            ?: throw IOException("Document name unavailable.")
        val ext = name.substringAfterLast('.', "").lowercase().ifEmpty {
            types.entries.firstOrNull { it.value == contentResolver.getType(uri) }?.key.orEmpty()
        }
        val bytes = contentResolver.openInputStream(uri)?.use {
            OfficeImport.read(it, ext, cacheDir)
        } ?: throw IOException("Cannot read this document.")
        return mapOf("name" to name, "type" to ext, "source" to uri.toString(), "bytes" to bytes)
    }

    private fun picture(uri: Uri): Map<String, Any> {
        val options = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        contentResolver.openInputStream(uri)?.use {
            android.graphics.BitmapFactory.decodeStream(it, null, options)
        }
        if (options.outWidth <= 0 || options.outHeight <= 0 ||
            options.outMimeType !in listOf("image/png", "image/jpeg") ||
            options.outWidth.toLong() * options.outHeight > 50000000L) {
            throw IOException("Choose a JPEG or PNG up to 50 megapixels.")
        }
        options.inJustDecodeBounds = false
        while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 1200) {
            options.inSampleSize *= 2
        }
        val bitmap = contentResolver.openInputStream(uri)?.use {
            android.graphics.BitmapFactory.decodeStream(it, null, options)
        } ?: throw IOException("Could not read image.")
        try {
            val stream = java.io.ByteArrayOutputStream()
            if (!bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, stream)) {
                throw IOException("Could not prepare image.")
            }
            return mapOf("bytes" to stream.toByteArray(), "width" to bitmap.width, "height" to bitmap.height)
        } finally {
            bitmap.recycle()
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != openCode && requestCode != copyCode && requestCode != pictureCode) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pending ?: return
        val bytes = output
        val original = source
        pending = null
        output = null
        source = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        files.execute {
            try {
                if (uri.scheme != "content") throw IOException("Select a document from Files.")
                val answer: Any = if (requestCode == pictureCode) {
                    picture(uri)
                } else if (requestCode == openCode) {
                    openWithGrant(uri)
                } else {
                    if (uri.toString() == original || bytes == null) throw IOException("Choose a new file.")
                    contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                        ?: throw IOException("Cannot write the copy.")
                    true
                }
                runOnUiThread { result.success(answer) }
            } catch (e: Exception) {
                val message = if (e is IOException) e.message else null
                runOnUiThread { result.error("file", message ?: "Unable to access this document.", null) }
            }
        }
    }

    override fun onDestroy() {
        files.shutdown()
        super.onDestroy()
    }
}
