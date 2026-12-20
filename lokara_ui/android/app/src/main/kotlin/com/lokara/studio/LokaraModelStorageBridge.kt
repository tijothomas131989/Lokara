package com.lokara.studio

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Scoped-storage-compliant shared phone-memory model export & SAF import bridge.
 *
 * - Export: streams installed models into public `Download/LOKARA/Models/<category>/`
 *   via `MediaStore.Downloads` (API 29+) with a `.lokara.json` metadata sidecar so
 *   models survive uninstalls and can be reused by other apps without re-downloading.
 * - Import: launches `Intent.ACTION_OPEN_DOCUMENT`, streams off the UI thread with
 *   a 128 KB fixed buffer (zero OOM), computes SHA-256, and registers in app storage.
 */
class LokaraModelStorageBridge(private val activity: Activity) {
    companion object {
        const val REQ_IMPORT_MODEL = 9205
    }

    private val executor = Executors.newSingleThreadExecutor()
    private var pendingImportResult: MethodChannel.Result? = null
    private var pendingImportCategory: String = "world"
    private var pendingImportModelId: String = ""

    fun exportModelToPhoneMemory(
        modelId: String,
        category: String,
        fileFormat: String,
        sha256: String,
        result: MethodChannel.Result
    ) {
        executor.execute {
            try {
                val src = File(activity.filesDir, "lokara_data/models/$modelId.$fileFormat")
                if (!src.exists()) {
                    activity.runOnUiThread {
                        result.error("NOT_FOUND", "Model file not found locally: $modelId.$fileFormat", null)
                    }
                    return@execute
                }
                val safeCategory = category.lowercase().replace(Regex("[^a-z0-9_-]"), "_")
                val fileName = "$modelId.$fileFormat"
                val relPath = "Download/LOKARA/Models/$safeCategory"

                val destLabel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                        put(MediaStore.Downloads.MIME_TYPE, "application/octet-stream")
                        put(MediaStore.Downloads.RELATIVE_PATH, relPath)
                        put(MediaStore.Downloads.IS_PENDING, 1)
                    }
                    val uri = activity.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                        ?: throw IllegalStateException("Cannot create MediaStore entry in $relPath")
                    try {
                        activity.contentResolver.openOutputStream(uri)?.use { out ->
                            src.inputStream().use { input ->
                                val buf = ByteArray(128 * 1024)
                                while (true) {
                                    val r = input.read(buf)
                                    if (r <= 0) break
                                    out.write(buf, 0, r)
                                }
                            }
                        } ?: throw IllegalStateException("Cannot open output stream for $fileName")
                        val done = ContentValues().apply {
                            put(MediaStore.Downloads.IS_PENDING, 0)
                        }
                        activity.contentResolver.update(uri, done, null, null)
                        writeSidecarJson(relPath, "$modelId.lokara.json", modelId, safeCategory, fileFormat, sha256, src.length())
                    } catch (e: Throwable) {
                        activity.contentResolver.delete(uri, null, null)
                        throw e
                    }
                    "$relPath/$fileName"
                } else {
                    @Suppress("DEPRECATION")
                    val dir = File(
                        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                        "LOKARA/Models/$safeCategory"
                    ).apply { mkdirs() }
                    val out = File(dir, fileName)
                    src.inputStream().use { input ->
                        out.outputStream().use { output -> input.copyTo(output, 128 * 1024) }
                    }
                    out.absolutePath
                }

                activity.runOnUiThread {
                    result.success(
                        mapOf(
                            "ok" to true,
                            "path" to destLabel,
                            "sizeBytes" to src.length()
                        )
                    )
                }
            } catch (t: Throwable) {
                activity.runOnUiThread {
                    result.error("EXPORT_MODEL_FAILED", t.message ?: "Export failed", null)
                }
            }
        }
    }

    private fun writeSidecarJson(
        relPath: String,
        sidecarName: String,
        modelId: String,
        category: String,
        fileFormat: String,
        sha256: String,
        sizeBytes: Long
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val json = """
            {"model_id":"$modelId","category":"$category","file_format":"$fileFormat","sha256":"$sha256","size_bytes":$sizeBytes}
        """.trimIndent()
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, sidecarName)
            put(MediaStore.Downloads.MIME_TYPE, "application/json")
            put(MediaStore.Downloads.RELATIVE_PATH, relPath)
        }
        val uri = activity.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return
        activity.contentResolver.openOutputStream(uri)?.use { it.write(json.toByteArray(Charsets.UTF_8)) }
    }

    fun startImportPicker(category: String, modelId: String, result: MethodChannel.Result) {
        if (pendingImportResult != null) {
            result.error("BUSY", "Another import picker is already open.", null)
            return
        }
        pendingImportCategory = category
        pendingImportModelId = modelId
        pendingImportResult = result

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        try {
            activity.startActivityForResult(intent, REQ_IMPORT_MODEL)
        } catch (t: Throwable) {
            pendingImportResult = null
            result.error("PICKER_FAILED", t.message ?: "Could not open file picker", null)
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_IMPORT_MODEL) return false
        val res = pendingImportResult ?: return true
        val cat = pendingImportCategory
        val requestedModelId = pendingImportModelId
        pendingImportResult = null

        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            res.success(null)
            return true
        }

        executor.execute {
            try {
                var displayName = "imported_model.gguf"
                activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) {
                        val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) displayName = c.getString(idx) ?: displayName
                    }
                }
                val ext = displayName.substringAfterLast('.', "gguf").lowercase()
                val modelId = requestedModelId.ifBlank {
                    displayName.substringBeforeLast('.').lowercase().replace(Regex("[^a-z0-9_]+"), "_")
                }
                val destDir = File(activity.filesDir, "lokara_data/models").apply { mkdirs() }
                val tmpFile = File(destDir, "$modelId.$ext.import.tmp")
                val finalFile = File(destDir, "$modelId.$ext")

                val digest = MessageDigest.getInstance("SHA-256")
                var total = 0L
                val buf = ByteArray(128 * 1024)
                activity.contentResolver.openInputStream(uri)?.use { input ->
                    tmpFile.outputStream().use { out ->
                        while (true) {
                            val r = input.read(buf)
                            if (r <= 0) break
                            out.write(buf, 0, r)
                            digest.update(buf, 0, r)
                            total += r
                        }
                    }
                } ?: throw IllegalStateException("Cannot read selected file.")

                if (finalFile.exists()) finalFile.delete()
                if (!tmpFile.renameTo(finalFile)) {
                    tmpFile.copyTo(finalFile, overwrite = true)
                    tmpFile.delete()
                }
                val sha = digest.digest().joinToString("") { "%02x".format(it) }
                activity.runOnUiThread {
                    res.success(
                        mapOf(
                            "modelId" to modelId,
                            "category" to cat,
                            "fileName" to displayName,
                            "fileFormat" to ext,
                            "path" to finalFile.absolutePath,
                            "sizeBytes" to total,
                            "sha256" to sha
                        )
                    )
                }
            } catch (t: Throwable) {
                activity.runOnUiThread {
                    res.error("IMPORT_FAILED", t.message ?: "Model import failed", null)
                }
            }
        }
        return true
    }

    fun shutdown() {
        executor.shutdownNow()
    }
}
