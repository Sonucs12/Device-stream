package com.example.device_stream

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException

/**
 * Lets the viewer app chosen by the user read one downloaded file. It is not
 * exported and is read-only. Unindexed videos require a separate exact grant.
 */
class DownloadsProvider : ContentProvider() {
    companion object {
        // Videos missing from MediaStore have no system URI. Never resolve a
        // caller-supplied path. Only serve a specific user-selected video.
        private val grants = linkedMapOf<Uri, File>()

        fun videoUri(packageName: String, file: File): Uri = synchronized(grants) {
            val uri = Uri.Builder().scheme("content").authority("$packageName.files")
                .appendPath("video").appendPath(java.util.UUID.randomUUID().toString())
                .appendPath(file.name).build()
            if (grants.size >= 32) grants.remove(grants.keys.first())
            grants[uri] = file
            uri
        }
    }

    override fun onCreate() = true

    private fun fileFor(uri: Uri): File {
        if (uri.pathSegments.size != 1) {
            val video = synchronized(grants) { grants[uri] } ?: throw FileNotFoundException()
            if (video.canonicalFile != video || !video.isFile) throw FileNotFoundException()
            return video
        }
        val root = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            "DeviceStream",
        ).canonicalFile
        val file = File(root, uri.lastPathSegment ?: "").canonicalFile
        if (file.parentFile != root || !file.isFile) throw FileNotFoundException()
        return file
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("Read only")
        return ParcelFileDescriptor.open(fileFor(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri): String {
        val extension = (uri.lastPathSegment ?: "").substringAfterLast('.', "").lowercase()
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
            ?: "application/octet-stream"
    }

    // Viewer apps ask for the name and size.
    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val file = fileFor(uri)
        val columns: Array<String> = projection?.map { it }?.toTypedArray()
            ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val cursor = MatrixCursor(columns)
        cursor.addRow(
            columns.map<String, Any?> {
                when (it) {
                    OpenableColumns.DISPLAY_NAME -> file.name
                    OpenableColumns.SIZE -> file.length()
                    else -> null
                }
            },
        )
        return cursor
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ) = 0
}
