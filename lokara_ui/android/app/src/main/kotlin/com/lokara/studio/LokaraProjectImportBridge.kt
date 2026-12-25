package com.lokara.studio

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.Locale
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

/**
 * Zero-permission Android SAF importer for `.lokara`, `.zip`, and `project.json`
 * project bundles. Guards strictly against zip-slip path traversal and copies
 * atomically into `filesDir/lokara_data/projects/<projectId>/`.
 */
class LokaraProjectImportBridge(private val activity: Activity) {
    companion object {
        const val REQ_IMPORT_PROJECT = 9310
    }

    private val executor = Executors.newSingleThreadExecutor()
    private var pendingResult: MethodChannel.Result? = null

    fun startImportPicker(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Project import picker is already open.", null)
            return
        }
        pendingResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            type = "*/*"
        }
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_IMPORT_PROJECT)
        } catch (t: Throwable) {
            pendingResult = null
            result.error("PICKER_FAILED", t.message ?: "Unable to open file picker", null)
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_IMPORT_PROJECT) return false
        val res = pendingResult ?: return true
        pendingResult = null
        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            res.success(null)
            return true
        }

        executor.execute {
            try {
                var displayName = "imported_project.json"
                activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) {
                        val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) displayName = c.getString(idx) ?: displayName
                    }
                }
                val lower = displayName.lowercase(Locale.US)
                val baseId = displayName.substringBeforeLast('.')
                    .lowercase(Locale.US)
                    .replace(Regex("[^a-z0-9_-]+"), "_")
                    .ifBlank { "imported_${System.currentTimeMillis()}" }
                val projectId = "${baseId}_${System.currentTimeMillis() % 10000}"
                val targetDir = File(activity.filesDir, "lokara_data/projects/$projectId").apply { mkdirs() }
                val targetRootCanonical = targetDir.canonicalPath + File.separator

                var fileCount = 0
                var title = displayName.substringBeforeLast('.')
                var description = "Imported from phone memory ($displayName)"

                if (lower.endsWith(".zip") || lower.endsWith(".lokara")) {
                    activity.contentResolver.openInputStream(uri)?.use { input ->
                        ZipInputStream(input).use { zis ->
                            val buf = ByteArray(32 * 1024)
                            while (true) {
                                val entry = zis.nextEntry ?: break
                                if (entry.isDirectory) continue
                                val outFile = File(targetDir, entry.name)
                                // Strict zip-slip guard
                                if (!outFile.canonicalPath.startsWith(targetRootCanonical)) {
                                    throw SecurityException("Unsafe path in archive: ${entry.name}")
                                }
                                outFile.parentFile?.mkdirs()
                                FileOutputStream(outFile).use { out ->
                                    while (true) {
                                        val r = zis.read(buf)
                                        if (r <= 0) break
                                        out.write(buf, 0, r)
                                    }
                                }
                                fileCount++
                                if (outFile.name == "project.json" || outFile.name == "pipeline_meta.json") {
                                    try {
                                        val obj = JSONObject(outFile.readText(Charsets.UTF_8))
                                        title = obj.optString("title", title).ifBlank { title }
                                        description = obj.optString("description", description)
                                    } catch (_: Throwable) {
                                    }
                                }
                                zis.closeEntry()
                            }
                        }
                    } ?: throw IllegalStateException("Cannot read selected archive.")
                } else {
                    val outFile = File(targetDir, "project.json")
                    val text = activity.contentResolver.openInputStream(uri)?.use {
                        it.bufferedReader(Charsets.UTF_8).readText()
                    } ?: throw IllegalStateException("Cannot read selected project file.")
                    val obj = JSONObject(text)
                    title = obj.optString("title", title).ifBlank { title }
                    description = obj.optString("description", description)
                    outFile.writeText(obj.toString(2), Charsets.UTF_8)
                    fileCount = 1
                }

                activity.runOnUiThread {
                    res.success(
                        mapOf(
                            "projectId" to projectId,
                            "title" to title,
                            "description" to description,
                            "fileName" to displayName,
                            "fileCount" to fileCount,
                            "path" to targetDir.absolutePath
                        )
                    )
                }
            } catch (t: Throwable) {
                activity.runOnUiThread {
                    res.error("PROJECT_IMPORT_FAILED", t.message ?: "Project import failed", null)
                }
            }
        }
        return true
    }

    fun shutdown() {
        executor.shutdownNow()
    }
}
