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
        "csv" to "text/csv",
        "tsv" to "text/tab-separated-values",
        "txt" to "text/plain",
        "jpg" to "image/jpeg",
        "png" to "image/png",
        "webp" to "image/webp",
        "odt" to "application/vnd.oasis.opendocument.text",
        "ods" to "application/vnd.oasis.opendocument.spreadsheet",
        "odp" to "application/vnd.oasis.opendocument.presentation",
        "doc" to "application/msword",
        "xls" to "application/vnd.ms-excel",
        "ppt" to "application/vnd.ms-powerpoint",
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
    private val createCode = 6104
    private val copyCode = 6102

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        receive(intent)
        bridge = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "docsyaar/storage")
        bridge.setMethodCallHandler { call, result ->
                when {
                    call.method == "pdfPages" -> {
                        val bytes = call.arguments as ByteArray
                        files.execute {
                            val pages = runCatching { renderPages(bytes) }.getOrNull()
                            runOnUiThread { result.success(pages) }
                        }
                    }
                    call.method == "officeAvailable" -> result.success(
                        android.os.Build.VERSION.SDK_INT >= 26 && runCatching {
                            assets.open("office/app.js").use { it.read() >= 0 }
                        }.getOrDefault(false)
                    )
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
                                                Uri.parse(link), Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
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
                            } catch (e: Exception) {
                                val message = if (e is IOException) e.message else null
                                runOnUiThread { result.error("unavailable", message ?: "Select this file again.", null) }
                            }
                        }
                    }
                    pending != null -> result.error("busy", "Finish the current file request first.", null)
                    call.method == "openOffice" -> {
                        val ext = call.argument<String>("type")
                        val key = call.argument<String>("key")
                        val bytes = call.argument<ByteArray>("bytes")
                        if (ext !in listOf("docx", "xlsx", "pptx", "doc", "xls", "ppt") || key == null ||
                            !key.matches(Regex("sample|[0-9a-f]{64}")) || bytes == null ||
                            bytes.isEmpty() || bytes.size > OfficeImport.MAX_BYTES) {
                            result.error("invalid", "Invalid Office document", null)
                        } else {
                            pending = result
                            val request = Intent(this, OfficeActivity::class.java)
                                .putExtra("type", ext).putExtra("key", key)
                                .putExtra("source", call.argument<String>("source"))
                                .putExtra("revision", call.argument<ByteArray>("revision"))
                                .putExtra("name", call.argument<String>("name"))
                            files.execute {
                                try {
                                    checkMemory(bytes.size.toLong())
                                    val file = java.io.File.createTempFile("office-", ".input", noBackupFilesDir)
                                    file.writeBytes(bytes)
                                    request.putExtra("file", file.name)
                                    runOnUiThread { launch(request, 6105, result) }
                                } catch (e: Exception) {
                                    runOnUiThread {
                                        pending = null
                                        result.error("office", "Could not stage document", null)
                                    }
                                }
                            }
                        }
                    }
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
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                            type = "*/*"
                            // Providers can label readable attachments with arbitrary MIME types.
                            // Inspect the bounded stream before selecting a viewer.
                            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                        }
                        launch(intent, openCode, result)
                    }
                    call.method in listOf("share", "print", "saveOriginal", "backup") -> {
                        val ext = call.argument<String>("type")
                        val mime = types[ext]
                        val uri = Uri.parse(call.argument<String>("source") ?: "")
                        files.execute {
                            try {
                                require(ext != null && mime != null)
                                if (call.method == "backup") {
                                    val backup = backupFile(uri)
                                    if (!backup.isFile) throw IOException("No first-save backup for this file.")
                                    checkMemory(backup.length())
                                    val raw = backup.readBytes()
                                    runOnUiThread { result.success(raw) }
                                } else {
                                    val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
                                    require(bytes.isNotEmpty() && bytes.size <= OfficeImport.MAX_BYTES)
                                    if (call.method == "saveOriginal") {
                                        require(ext in listOf("docx", "xlsx", "pptx"))
                                        saveOriginal(uri, requireNotNull(call.argument<ByteArray>("revision")), bytes)
                                        runOnUiThread { result.success(true) }
                                    } else {
                                        val share = if (call.method == "share") shareIntent(bytes, ext, mime) else null
                                        runOnUiThread {
                                            try {
                                                if (share != null) startActivity(share) else printPdf(bytes)
                                                result.success(true)
                                            } catch (_: Exception) { result.error("file","No handler available.",null) }
                                        }
                                    }
                                }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("file",e.message ?: "File action failed.",null) }
                            }
                        }
                    }
                    call.method == "saveCopy" || call.method == "create" -> {
                        val ext = call.argument<String>("type")
                        val mime = types[ext]
                        val bytes = call.argument<ByteArray>("bytes")
                        if (mime == null || bytes == null || bytes.isEmpty() || bytes.size > OfficeImport.MAX_BYTES) {
                            result.error("invalid", "Invalid document or copy exceeds 24 MiB.", null)
                        } else {
                            output = bytes
                            source = call.argument<String>("source")
                            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = mime
                                putExtra(Intent.EXTRA_TITLE, "DocsYaar-copy.$ext")
                                putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                            }
                            launch(intent, if (call.method == "create") createCode else copyCode, result)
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

    private fun openWithGrant(uri: Uri, flags: Int = 0): Map<String, Any> {
        val doc = readDocument(uri)
        try {
            val write = flags and Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or write)
        } catch (_: SecurityException) {
            // Shares can be temporary. Let the user browse again when access expires.
        }
        return doc
    }

    private fun readDocument(uri: Uri): Map<String, Any> {
        val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
            ?.trim().orEmpty()
        val suffix = name.substringAfterLast('.', "").lowercase()
        val hint = if (suffix in types) suffix else {
            val mime = contentResolver.getType(uri)?.substringBefore(';')?.trim()?.lowercase()
            when (mime) {
                "application/csv", "text/csv" -> "csv"
                "text/tab-separated-values" -> "tsv"
                "text/plain" -> "txt"
                else -> ""
            }
        }
        val size = contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)
            ?.use { if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null }
        checkMemory(size?.takeIf { it > 0 } ?: OfficeImport.MAX_BYTES.toLong())
        val revision = SafeSave.digest()
        val document = contentResolver.openInputStream(uri)?.use {
            OfficeImport.openAttachment(java.security.DigestInputStream(it, revision), hint, cacheDir)
        } ?: throw IOException("Cannot read this document.")
        if (document.type in listOf("jpg", "png", "webp")) {
            val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            android.graphics.BitmapFactory.decodeByteArray(document.bytes, 0, document.bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0 ||
                bounds.outWidth.toLong() * bounds.outHeight > 50000000L ||
                bounds.outMimeType != types[document.type]) {
                throw IOException("Choose a valid image up to 50 megapixels.")
            }
        }
        checkMemory(document.bytes.size.toLong())
        return mapOf("rowNumbers" to document.rowNumbers, "headings" to document.headings, "revision" to revision.digest(), "name" to name.ifBlank { "Document.${document.type}" }, "type" to document.type, "source" to uri.toString(), "bytes" to document.bytes)
    }

    // Compose fonts, masks and transparency together. Keep the total raster
    // budget bounded, retaining the existing vector reader for long reports.
    private fun renderPages(bytes: ByteArray): List<ByteArray>? {
        require(bytes.size in 1..OfficeImport.MAX_BYTES)
        val file = java.io.File.createTempFile("page-", ".pdf", cacheDir)
        try {
            file.writeBytes(bytes)
            return android.os.ParcelFileDescriptor.open(file, android.os.ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                android.graphics.pdf.PdfRenderer(descriptor).use { renderer ->
                    val count = renderer.pageCount
                    if (count !in 1..4) return null
                    var remaining = 10 * 1024 * 1024
                    List(count) { index ->
                        renderer.openPage(index).use { page ->
                            val scale = minOf(
                                3.0, 3072.0 / maxOf(page.width, page.height),
                                kotlin.math.sqrt(5000000.0 / count / page.width / page.height)
                            )
                            val bitmap = android.graphics.Bitmap.createBitmap(
                                (page.width * scale).toInt(), (page.height * scale).toInt(),
                                android.graphics.Bitmap.Config.ARGB_8888
                            )
                            try {
                                bitmap.eraseColor(android.graphics.Color.WHITE)
                                page.render(bitmap, null, null, android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                val out = java.io.ByteArrayOutputStream()
                                check(bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out))
                                remaining -= out.size()
                                if (remaining < 0) return null
                                out.toByteArray()
                            } finally {
                                bitmap.recycle()
                            }
                        }
                    }
                }
            }
        } finally {
            file.delete()
        }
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
        if (requestCode == 6105) {
            val reply = pending
            pending = null
            reply?.success(resultCode == Activity.RESULT_OK)
            return
        }
        if (requestCode != openCode && requestCode != copyCode && requestCode != pictureCode && requestCode != createCode) {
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
                    openWithGrant(uri, data?.flags ?: 0)
                } else {
                    if (uri.toString() == original || bytes == null) throw IOException("Choose a new file.")
                    contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                        ?: throw IOException("Cannot write the copy.")
                    if (requestCode == createCode) openWithGrant(uri, data?.flags ?: 0) else true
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
