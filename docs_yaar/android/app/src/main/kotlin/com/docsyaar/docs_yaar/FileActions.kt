package com.docsyaar.docs_yaar

import android.app.Activity
import android.app.ActivityManager
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.*
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException
import java.util.UUID

internal fun Activity.checkMemory(size: Long) {
    if (size > OfficeImport.MAX_BYTES) throw IOException("File exceeds 24 MiB.")
    val info = ActivityManager.MemoryInfo()
    (getSystemService(Activity.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(info)
    val runtime = Runtime.getRuntime()
    val headroom = runtime.maxMemory() - runtime.totalMemory() + runtime.freeMemory()
    if (info.lowMemory || info.availMem < size * 8 || headroom < size * 4) {
        throw IOException("Not enough free memory. Close other apps or choose a smaller file.")
    }
}

internal fun Activity.backupFile(uri: Uri): File {
    val key = SafeSave.digest().digest(uri.toString().toByteArray()).joinToString("") { "%02x".format(it) }
    return File(noBackupFilesDir, "$key.original")
}

internal fun Activity.saveOriginal(uri: Uri, expected: ByteArray, bytes: ByteArray) {
    if (uri.scheme != "content" || contentResolver.persistedUriPermissions.none { it.uri == uri && it.isWritePermission })
        throw IOException("Reopen with Browse for write access or save a copy.")
    SafeSave.save(object : SafeSave.Target {
        override fun read() = contentResolver.openInputStream(uri) ?: throw IOException("Cannot read original.")
        override fun replace() = contentResolver.openOutputStream(uri, "wt") ?: throw IOException("Cannot write original.")
    }, backupFile(uri), expected, bytes)
}

internal fun Activity.shareIntent(bytes: ByteArray, ext: String, mime: String): Intent {
    val dir = File(cacheDir,"outgoing").apply { mkdirs() }
    dir.listFiles()?.filter { it.lastModified() < System.currentTimeMillis()-86400000L }?.forEach { it.delete() }
    val file = File(dir,"DocsYaar-${UUID.randomUUID()}.$ext")
    file.writeBytes(bytes)
    val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
    return Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
        type = mime
        putExtra(Intent.EXTRA_STREAM, uri)
        clipData = ClipData.newRawUri("DocsYaar",uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }, "Share a copy")
}

internal fun Activity.printPdf(bytes: ByteArray) {
    val manager = getSystemService(Activity.PRINT_SERVICE) as PrintManager
    manager.print("DocsYaar", object : PrintDocumentAdapter() {
        override fun onLayout(old: PrintAttributes?, current: PrintAttributes, signal: CancellationSignal,
                              callback: LayoutResultCallback, extras: Bundle?) {
            if (signal.isCanceled) return callback.onLayoutCancelled()
            val info = PrintDocumentInfo.Builder("DocsYaar.pdf")
                .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                .setPageCount(PrintDocumentInfo.PAGE_COUNT_UNKNOWN).build()
            callback.onLayoutFinished(info, old != current)
        }
        override fun onWrite(pages: Array<out PageRange>, destination: ParcelFileDescriptor,
                             signal: CancellationSignal, callback: WriteResultCallback) {
            Thread {
                try {
                    ParcelFileDescriptor.AutoCloseOutputStream(destination).use {
                        if (!signal.isCanceled) it.write(bytes)
                    }
                    if (signal.isCanceled) callback.onWriteCancelled()
                    else callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
                } catch (_: IOException) { callback.onWriteFailed("Could not print this PDF.") }
            }.start()
        }
    }, null)
}
