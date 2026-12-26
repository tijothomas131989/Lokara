package com.lokara.studio

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

/**
 * Shared phone-memory AI model storage & zero-copy SAF import bridge.
 *
 * Design principles:
 * - AI models NEVER stay inside app-private `filesDir` after download or import.
 * - Downloads publish directly to public `Download/LOKARA/Models/<category>/`
 *   (via `MediaStore.Downloads` on API 29+) so they survive uninstalls & APK updates.
 * - Imports use `ACTION_OPEN_DOCUMENT` with `takePersistableUriPermission` and
 *   remember the external URI in `model_locations.json` — ZERO multi-GB copy!
 * - Inference resolves the remembered phone-memory path/URI and loads into RAM on demand.
 */
class LokaraModelStorageBridge(private val activity: Activity) {
    companion object {
        const val REQ_IMPORT_MODEL = 9205
        const val REQ_PICK_FOLDER = 9206
        private val registryLock = Any()

        private fun registryFile(context: Context): File {
            val dir = File(context.filesDir, "lokara_data/settings").apply { mkdirs() }
            return File(dir, "model_locations.json")
        }

        private fun nowUtcIso(): String {
            val fmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            fmt.timeZone = TimeZone.getTimeZone("UTC")
            return fmt.format(Date())
        }

        private fun loadRegistryLocked(context: Context): JSONObject {
            val f = registryFile(context)
            if (!f.exists()) return JSONObject().apply { put("models", JSONObject()) }
            return try {
                val obj = JSONObject(f.readText())
                if (!obj.has("models")) obj.put("models", JSONObject())
                obj
            } catch (_: Throwable) {
                JSONObject().apply { put("models", JSONObject()) }
            }
        }

        private fun saveRegistryLocked(context: Context, root: JSONObject) {
            val f = registryFile(context)
            val tmp = File(f.parentFile, "${f.name}.${System.nanoTime()}.tmp")
            tmp.writeText(root.toString())
            if (!tmp.renameTo(f)) {
                tmp.copyTo(f, overwrite = true)
                tmp.delete()
            }
        }

        fun recordModelLocation(
            context: Context,
            modelId: String,
            category: String,
            fileName: String,
            fileFormat: String,
            uriString: String,
            displayPath: String,
            sizeBytes: Long,
            sha256: String,
            storageKind: String,
            persistableGranted: Boolean = true,
            status: String = "READY"
        ) {
            synchronized(registryLock) {
                val root = loadRegistryLocked(context)
                val models = root.optJSONObject("models") ?: JSONObject().also { root.put("models", it) }
                models.put(
                    modelId,
                    JSONObject().apply {
                        put("modelId", modelId)
                        put("category", category)
                        put("fileName", fileName)
                        put("fileFormat", fileFormat)
                        put("uri", uriString)
                        put("displayPath", displayPath)
                        put("sizeBytes", sizeBytes)
                        put("sha256", sha256)
                        put("storageKind", storageKind)
                        put("persistableGranted", persistableGranted)
                        put("status", status)
                        put("lastVerifiedUtc", nowUtcIso())
                        put("registeredAtUtc", nowUtcIso())
                    }
                )
                saveRegistryLocked(context, root)
            }
        }

        private fun updateStatusLocked(context: Context, modelId: String, status: String, persistableGranted: Boolean) {
            synchronized(registryLock) {
                val root = loadRegistryLocked(context)
                val models = root.optJSONObject("models") ?: return
                val m = models.optJSONObject(modelId) ?: return
                m.put("status", status)
                m.put("persistableGranted", persistableGranted)
                m.put("lastVerifiedUtc", nowUtcIso())
                saveRegistryLocked(context, root)
            }
        }

        fun getRegistrySnapshot(context: Context): Map<String, Any?> {
            synchronized(registryLock) {
                val root = loadRegistryLocked(context)
                val modelsObj = root.optJSONObject("models") ?: JSONObject()
                val out = mutableMapOf<String, Map<String, Any?>>()
                val keys = modelsObj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    val m = modelsObj.optJSONObject(k) ?: continue
                    out[k] = mapOf(
                        "modelId" to m.optString("modelId", k),
                        "category" to m.optString("category"),
                        "fileName" to m.optString("fileName"),
                        "fileFormat" to m.optString("fileFormat"),
                        "uri" to m.optString("uri"),
                        "displayPath" to m.optString("displayPath"),
                        "sizeBytes" to m.optLong("sizeBytes", 0L),
                        "sha256" to m.optString("sha256"),
                        "storageKind" to m.optString("storageKind"),
                        "persistableGranted" to m.optBoolean("persistableGranted", true),
                        "status" to m.optString("status", "READY"),
                        "lastVerifiedUtc" to m.optString("lastVerifiedUtc", m.optString("registeredAtUtc")),
                        "registeredAtUtc" to m.optString("registeredAtUtc")
                    )
                }
                return mapOf(
                    "defaultFolderUri" to root.optString("defaultFolderUri", ""),
                    "defaultFolderLabel" to root.optString("defaultFolderLabel", "Download/LOKARA/Models"),
                    "models" to out
                )
            }
        }

        fun removeModelLocation(context: Context, modelId: String): Boolean {
            synchronized(registryLock) {
                val root = loadRegistryLocked(context)
                val models = root.optJSONObject("models") ?: return false
                val had = models.has(modelId)
                models.remove(modelId)
                if (had) saveRegistryLocked(context, root)
                return had
            }
        }

        fun verifyModelLocation(context: Context, modelId: String): Map<String, Any?> {
            val snap = getRegistrySnapshot(context)
            @Suppress("UNCHECKED_CAST")
            val models = snap["models"] as? Map<String, Map<String, Any?>> ?: emptyMap()
            val entry = models[modelId] ?: return mapOf("exists" to false, "status" to "MISSING", "reason" to "Location not registered.")
            val uriStr = entry["uri"] as? String ?: ""
            val storageKind = entry["storageKind"] as? String ?: ""
            val displayPath = entry["displayPath"] as? String ?: ""
            var persistableOk = (entry["persistableGranted"] as? Boolean) ?: true
            var status = "MISSING"
            var readable = false

            try {
                when {
                    uriStr.startsWith("content://") -> {
                        val u = Uri.parse(uriStr)
                        if (storageKind == "saf_uri") {
                            persistableOk = context.contentResolver.persistedUriPermissions.any {
                                it.uri == u && it.isReadPermission
                            }
                        }
                        readable = context.contentResolver.openFileDescriptor(u, "r")?.use { true } ?: false
                        status = if (readable) "READY" else if (!persistableOk) "PERMISSION_LOST" else "MISSING"
                    }
                    uriStr.startsWith("file://") -> {
                        readable = File(Uri.parse(uriStr).path ?: "").let { it.exists() && it.canRead() }
                        status = if (readable) "READY" else "MISSING"
                    }
                    displayPath.startsWith("/") -> {
                        readable = File(displayPath).let { it.exists() && it.canRead() }
                        status = if (readable) "READY" else "MISSING"
                    }
                }
            } catch (_: SecurityException) {
                readable = false
                persistableOk = false
                status = "PERMISSION_LOST"
            } catch (_: Throwable) {
                readable = false
                status = if (!persistableOk) "PERMISSION_LOST" else "MISSING"
            }

            var detailReason: String? = null
            if (readable) {
                val fileFormat = ((entry["fileFormat"] as? String) ?: "").lowercase(Locale.US)
                val probe = inspectModelFormatOnDisk(context, modelId, fileFormat, uriStr, displayPath)
                if (probe != null) {
                    status = probe.first
                    detailReason = probe.second
                    readable = false
                }
            }

            updateStatusLocked(context, modelId, status, persistableOk)
            val reason = detailReason ?: when (status) {
                "READY" -> "Ready on phone memory (loads into RAM on demand)."
                "PERMISSION_LOST" -> "Android revoked access to this file. Tap Relink to grant access again."
                "WRONG_FORMAT" -> "Downloaded file format does not match the required runtime format."
                "INCOMPATIBLE_BUNDLE" -> "Model archive format is incompatible with stock alibaba/MNN 3.2.0."
                else -> "File moved or deleted from phone memory. Tap Relink to locate it."
            }
            return mapOf(
                "exists" to readable,
                "status" to status,
                "persistableGranted" to persistableOk,
                "modelId" to modelId,
                "uri" to uriStr,
                "displayPath" to displayPath,
                "storageKind" to storageKind,
                "sizeBytes" to (entry["sizeBytes"] ?: 0L),
                "sha256" to (entry["sha256"] ?: ""),
                "reason" to reason
            )
        }

        private fun openLocationStream(context: Context, uriStr: String, displayPath: String): java.io.InputStream? {
            return try {
                when {
                    displayPath.startsWith("/") && File(displayPath).canRead() -> File(displayPath).inputStream()
                    uriStr.startsWith("content://") -> context.contentResolver.openInputStream(Uri.parse(uriStr))
                    uriStr.startsWith("file://") -> File(Uri.parse(uriStr).path ?: "").takeIf { it.canRead() }?.inputStream()
                    else -> null
                }
            } catch (_: Throwable) {
                null
            }
        }

        /**
         * Returns `(status, reason)` when a linked file on phone memory is readable but
         * structurally invalid for its declared runtime format; returns `null` when OK.
         */
        private fun inspectModelFormatOnDisk(
            context: Context,
            modelId: String,
            fileFormat: String,
            uriStr: String,
            displayPath: String
        ): Pair<String, String>? {
            return try {
                val idLc = modelId.lowercase(Locale.US)
                if (fileFormat == "onnx") {
                    val head = ByteArray(64)
                    val read = openLocationStream(context, uriStr, displayPath)?.use { it.read(head) } ?: return null
                    if (read < 16) {
                        return Pair("WRONG_FORMAT", "$modelId is empty or truncated ($read bytes). Re-download in Model Hub.")
                    }
                    val ascii = String(head, 0, read, Charsets.US_ASCII)
                    if (ascii.startsWith("version https://git-lfs")) {
                        return Pair("WRONG_FORMAT", "$modelId is a Git LFS pointer text file, not ONNX weights. Re-download in Model Hub.")
                    }
                    if (ascii.startsWith("<!DOCTYPE", ignoreCase = true) ||
                        ascii.startsWith("<html", ignoreCase = true) ||
                        ascii.startsWith("{\"error")
                    ) {
                        return Pair("WRONG_FORMAT", "$modelId contains an HTML/JSON error page instead of ONNX weights. Re-download in Model Hub.")
                    }
                    if (head[0] == 0x50.toByte() && head[1] == 0x4B.toByte() &&
                        head[2] == 0x03.toByte() && head[3] == 0x04.toByte()
                    ) {
                        return Pair(
                            "WRONG_FORMAT",
                            "$modelId is a ZIP/PyTorch (.pth/.zip) archive instead of an .onnx graph. Replace it with the verified ONNX file in Model Hub."
                        )
                    }
                }
                if ((idLc == "realistic_vision_v6_lcm" || idLc == "cyberrealistic_sd15") && fileFormat == "zip") {
                    val inspected = LokaraMnnRuntime.inspectArchiveCompatibility(context, uriStr, displayPath)
                    if (inspected != null) {
                        return inspected
                    }
                }
                null
            } catch (_: Throwable) {
                null
            }
        }

        /**
         * Publishes a verified staged download directly onto shared phone memory
         * (`Download/LOKARA/Models/<category>/`), records its URI in `model_locations.json`,
         * and deletes the temporary staging file so ZERO model bytes remain inside the app.
         */
        fun publishStagedModelToPhoneMemory(
            context: Context,
            modelId: String,
            category: String,
            fileName: String,
            fileFormat: String,
            stagedFile: File,
            sha256: String
        ): Map<String, Any> {
            val safeCategory = category.lowercase(Locale.US).replace(Regex("[^a-z0-9_-]"), "_").ifBlank { "shared" }
            val relPath = "Download/LOKARA/Models/$safeCategory"
            val sizeBytes = stagedFile.length()

            var publishedUri = ""
            var displayPath = ""
            var storageKind = "media_store"

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                try {
                    val values = ContentValues().apply {
                        put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                        put(MediaStore.Downloads.MIME_TYPE, "application/octet-stream")
                        put(MediaStore.Downloads.RELATIVE_PATH, relPath)
                        put(MediaStore.Downloads.IS_PENDING, 1)
                    }
                    val uri = context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                        ?: throw IllegalStateException("MediaStore insert returned null")
                    try {
                        context.contentResolver.openOutputStream(uri)?.use { out ->
                            stagedFile.inputStream().use { input ->
                                val buf = ByteArray(128 * 1024)
                                while (true) {
                                    val r = input.read(buf)
                                    if (r <= 0) break
                                    out.write(buf, 0, r)
                                }
                            }
                        } ?: throw IllegalStateException("Cannot open MediaStore stream")
                        val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
                        context.contentResolver.update(uri, done, null, null)
                        writeSidecarJson(context, relPath, "$modelId.lokara.json", modelId, safeCategory, fileFormat, sha256, sizeBytes)
                        publishedUri = uri.toString()
                        displayPath = "$relPath/$fileName"
                        storageKind = "media_store"
                    } catch (e: Throwable) {
                        context.contentResolver.delete(uri, null, null)
                        throw e
                    }
                } catch (_: Throwable) {
                    // Fallback to app external media folder (still outside internal app filesDir)
                    val extDir = File(context.getExternalFilesDir(null) ?: context.filesDir, "LOKARA/Models/$safeCategory").apply { mkdirs() }
                    val out = File(extDir, fileName)
                    if (out.exists()) out.delete()
                    stagedFile.copyTo(out, overwrite = true)
                    publishedUri = Uri.fromFile(out).toString()
                    displayPath = out.absolutePath
                    storageKind = "external_dir"
                }
            } else {
                @Suppress("DEPRECATION")
                val dir = File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "LOKARA/Models/$safeCategory"
                ).apply { mkdirs() }
                val out = File(dir, fileName)
                if (out.exists()) out.delete()
                stagedFile.copyTo(out, overwrite = true)
                publishedUri = Uri.fromFile(out).toString()
                displayPath = out.absolutePath
                storageKind = "external_dir"
            }

            // Always remove temporary staging copy so app data stays tiny
            try {
                if (stagedFile.exists()) stagedFile.delete()
            } catch (_: Throwable) {
            }

            recordModelLocation(
                context = context,
                modelId = modelId,
                category = safeCategory,
                fileName = fileName,
                fileFormat = fileFormat,
                uriString = publishedUri,
                displayPath = displayPath,
                sizeBytes = sizeBytes,
                sha256 = sha256,
                storageKind = storageKind
            )

            return mapOf(
                "uri" to publishedUri,
                "displayPath" to displayPath,
                "storageKind" to storageKind,
                "sizeBytes" to sizeBytes
            )
        }

        private fun writeSidecarJson(
            context: Context,
            relPath: String,
            sidecarName: String,
            modelId: String,
            category: String,
            fileFormat: String,
            sha256: String,
            sizeBytes: Long
        ) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
            try {
                val json = """
                    {"model_id":"$modelId","category":"$category","file_format":"$fileFormat","sha256":"$sha256","size_bytes":$sizeBytes}
                """.trimIndent()
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, sidecarName)
                    put(MediaStore.Downloads.MIME_TYPE, "application/json")
                    put(MediaStore.Downloads.RELATIVE_PATH, relPath)
                }
                val uri = context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return
                context.contentResolver.openOutputStream(uri)?.use { it.write(json.toByteArray(Charsets.UTF_8)) }
            } catch (_: Throwable) {
            }
        }
    }

    private val executor = Executors.newSingleThreadExecutor()
    private var pendingImportResult: MethodChannel.Result? = null
    private var pendingFolderResult: MethodChannel.Result? = null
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
                    // Already stored externally? Check remembered location!
                    val verified = verifyModelLocation(activity, modelId)
                    if (verified["exists"] == true) {
                        activity.runOnUiThread {
                            result.success(
                                mapOf(
                                    "ok" to true,
                                    "path" to (verified["displayPath"] ?: ""),
                                    "sizeBytes" to (verified["sizeBytes"] ?: 0L)
                                )
                            )
                        }
                        return@execute
                    }
                    activity.runOnUiThread {
                        result.error("NOT_FOUND", "Model file not found locally: $modelId.$fileFormat", null)
                    }
                    return@execute
                }
                val published = publishStagedModelToPhoneMemory(
                    context = activity,
                    modelId = modelId,
                    category = category,
                    fileName = "$modelId.$fileFormat",
                    fileFormat = fileFormat,
                    stagedFile = src,
                    sha256 = sha256
                )
                activity.runOnUiThread {
                    result.success(
                        mapOf(
                            "ok" to true,
                            "path" to (published["displayPath"] ?: ""),
                            "uri" to (published["uri"] ?: ""),
                            "sizeBytes" to (published["sizeBytes"] ?: 0L)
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

    /**
     * Zero-copy SAF import: grants persistable read permission, hashes off-thread,
     * and remembers the phone-memory URI in `model_locations.json` (never copies GBs into app!).
     */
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
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
            type = "*/*"
        }
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_IMPORT_MODEL)
        } catch (t: Throwable) {
            pendingImportResult = null
            result.error("PICKER_FAILED", t.message ?: "Could not open file picker", null)
        }
    }

    fun startFolderPicker(result: MethodChannel.Result) {
        if (pendingFolderResult != null) {
            result.error("BUSY", "Folder picker is already open.", null)
            return
        }
        pendingFolderResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
        }
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_PICK_FOLDER)
        } catch (t: Throwable) {
            pendingFolderResult = null
            result.error("FOLDER_PICKER_FAILED", t.message ?: "Could not open folder picker", null)
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == REQ_PICK_FOLDER) {
            val res = pendingFolderResult ?: return true
            pendingFolderResult = null
            val treeUri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (treeUri == null) {
                res.success(null)
                return true
            }
            try {
                val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                activity.contentResolver.takePersistableUriPermission(treeUri, flags)
            } catch (_: Throwable) {
            }
            val label = treeUri.lastPathSegment?.substringAfter(':') ?: treeUri.toString()
            synchronized(registryLock) {
                val root = loadRegistryLocked(activity)
                root.put("defaultFolderUri", treeUri.toString())
                root.put("defaultFolderLabel", label)
                saveRegistryLocked(activity, root)
            }
            res.success(mapOf("uri" to treeUri.toString(), "label" to label))
            return true
        }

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

        // Persist permission so LOKARA can load this file from phone memory on demand after restarts
        var persistableGranted = false
        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
            persistableGranted = activity.contentResolver.persistedUriPermissions.any {
                it.uri == uri && it.isReadPermission
            }
        } catch (_: Throwable) {
            persistableGranted = false
        }

        executor.execute {
            try {
                var displayName = "imported_model.gguf"
                var fileSize = 0L
                activity.contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                    null,
                    null,
                    null
                )?.use { c ->
                    if (c.moveToFirst()) {
                        val nameIdx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (nameIdx >= 0) displayName = c.getString(nameIdx) ?: displayName
                        val sizeIdx = c.getColumnIndex(OpenableColumns.SIZE)
                        if (sizeIdx >= 0 && !c.isNull(sizeIdx)) fileSize = c.getLong(sizeIdx)
                    }
                }
                val ext = displayName.substringAfterLast('.', "gguf").lowercase(Locale.US)
                val modelId = requestedModelId.ifBlank {
                    inferCatalogModelId(displayName)
                        ?: displayName.substringBeforeLast('.').lowercase(Locale.US).replace(Regex("[^a-z0-9_]+"), "_")
                }

                // Zero-copy SHA-256 verification directly from phone memory (O(1) RAM, 0 MB copied into app!)
                val digest = MessageDigest.getInstance("SHA-256")
                var total = 0L
                val buf = ByteArray(128 * 1024)
                activity.contentResolver.openInputStream(uri)?.use { input ->
                    while (true) {
                        val r = input.read(buf)
                        if (r <= 0) break
                        digest.update(buf, 0, r)
                        total += r
                    }
                } ?: throw IllegalStateException("Cannot read selected file from phone memory.")

                if (total <= 0L && fileSize > 0L) total = fileSize
                val sha = digest.digest().joinToString("") { "%02x".format(it) }
                val displayPath = uri.lastPathSegment?.substringAfter(':') ?: displayName

                recordModelLocation(
                    context = activity,
                    modelId = modelId,
                    category = cat,
                    fileName = displayName,
                    fileFormat = ext,
                    uriString = uri.toString(),
                    displayPath = displayPath,
                    sizeBytes = total,
                    sha256 = sha,
                    storageKind = "saf_uri",
                    persistableGranted = persistableGranted,
                    status = "READY"
                )

                activity.runOnUiThread {
                    res.success(
                        mapOf(
                            "modelId" to modelId,
                            "category" to cat,
                            "fileName" to displayName,
                            "fileFormat" to ext,
                            "uri" to uri.toString(),
                            "path" to displayPath,
                            "sizeBytes" to total,
                            "sha256" to sha,
                            "storageKind" to "saf_uri",
                            "persistableGranted" to persistableGranted,
                            "status" to "READY"
                        )
                    )
                }
            } catch (t: Throwable) {
                activity.runOnUiThread {
                    res.error("IMPORT_FAILED", t.message ?: "Model reference import failed", null)
                }
            }
        }
        return true
    }

    private fun inferCatalogModelId(fileName: String): String? {
        val norm = fileName.lowercase(Locale.US).replace(Regex("[^a-z0-9]+"), "")
        val rules = listOf(
            "qwen352b" to "qwen3_5_2b",
            "qwen35" to "qwen3_5_2b",
            "gemma4e2b" to "gemma_4_e2b",
            "gemma4" to "gemma_4_e2b",
            "granite413b" to "granite_4_1_3b",
            "granite41" to "granite_4_1_3b",
            "phi4mini" to "phi_4_mini_3_8b",
            "ministral33b" to "ministral_3_3b",
            "ministral3" to "ministral_3_3b",
            "smollm3" to "smollm3_3b",
            "smolvlm2500m" to "smolvlm2_500m",
            "smolvlm2" to "smolvlm2_500m",
            "depthanythingv2" to "depth_anything_v2_small",
            "depthanything3" to "depth_anything_3_small",
            "da3small" to "depth_anything_3_small",
            "midasv21" to "midas_v2_1_small",
            "midas" to "midas_v2_1_small",
            "kokoro82m" to "kokoro_82m",
            "kokoro" to "kokoro_82m",
            "stableaudio" to "stable_audio_open_small",
            "whispersmallml" to "whisper_small_ml",
            "whispermalayalam" to "whisper_small_ml",
            "whisperbase" to "whisper_base",
            "realisticvision" to "realistic_vision_v6_lcm",
            "cyberrealistic" to "cyberrealistic_sd15",
            "sanasprint" to "sana_sprint_0_6b",
            "realesrganx4" to "realesrgan_x4plus",
            "x4v3" to "realesrgan_general_x4v3",
            "triposr" to "triposr",
            "anny" to "anny",
            "edgetam" to "edgetam",
            "mobilesam" to "mobilesam",
            "u2netp" to "u2netp",
            "indictrans2" to "indictrans2_distilled_200m",
            "indicf5" to "indic_f5"
        )
        return rules.firstOrNull { norm.contains(it.first) }?.second
    }

    fun shutdown() {
        executor.shutdownNow()
    }
}
