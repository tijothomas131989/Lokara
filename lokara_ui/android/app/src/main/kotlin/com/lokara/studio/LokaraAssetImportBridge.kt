package com.lokara.studio

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Zero-permission SAF importer for photoreal glTF 2.0 (`.glb`) worlds/studio packs
 * (Blender, Poly Haven, TRELLIS.2 exports) and equirectangular skybox photos (`.jpg`/`.png`).
 *
 * - Streams `.glb` payloads off the UI thread with a 128 KB buffer (safe for large scans).
 * - Verifies `glTF` binary header magic (`0x46546C67`) and version `2`, plus free disk headroom.
 * - Downscales skybox panorama photos off the UI thread (`maxWidth = 1024`) to keep RAM tight.
 * - Writes both atomically (`.tmp` + rename) inside the project's world bundle directory.
 */
class LokaraAssetImportBridge(private val activity: Activity) {
    companion object {
        const val REQ_PICK_GLB = 4930
        const val REQ_PICK_SKY_PHOTO = 4931
        private const val MIN_FREE_HEADROOM_BYTES = 250L * 1024L * 1024L
        private const val MAX_SKY_WIDTH = 1024
        private const val MAX_SKY_HEIGHT = 1024
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var pendingGlbResult: MethodChannel.Result? = null
    private var pendingGlbDestDir: File? = null

    private var pendingSkyResult: MethodChannel.Result? = null
    private var pendingSkyDestDir: File? = null

    private fun safeSegment(raw: String): String =
        raw.trim().replace(Regex("[^a-zA-Z0-9._-]"), "_").ifBlank { "default" }

    private fun worldSceneDir(projectId: String, worldId: String): File {
        val root = File(activity.filesDir, "lokara_data/projects")
        return File(root, "${safeSegment(projectId)}/worlds/${safeSegment(worldId)}/scene").apply {
            mkdirs()
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            activity.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun querySizeBytes(uri: Uri): Long? {
        return try {
            activity.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.SIZE),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst() && !cursor.isNull(0)) cursor.getLong(0) else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    fun startPickGlbAsset(
        projectId: String,
        worldId: String,
        result: MethodChannel.Result
    ) {
        if (pendingGlbResult != null || pendingSkyResult != null) {
            result.error("BUSY", "Another file picker is already open.", null)
            return
        }
        pendingGlbResult = result
        pendingGlbDestDir = worldSceneDir(projectId, worldId)
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                type = "*/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf("model/gltf-binary", "application/octet-stream", "*/*")
                )
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_PICK_GLB)
        } catch (t: Throwable) {
            pendingGlbResult = null
            pendingGlbDestDir = null
            result.error("PICKER_FAILED", t.message ?: "Unable to open GLB file picker.", null)
        }
    }

    fun startPickSkyPhoto(
        projectId: String,
        worldId: String,
        result: MethodChannel.Result
    ) {
        if (pendingGlbResult != null || pendingSkyResult != null) {
            result.error("BUSY", "Another file picker is already open.", null)
            return
        }
        pendingSkyResult = result
        pendingSkyDestDir = worldSceneDir(projectId, worldId)
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                type = "image/*"
                putExtra(Intent.EXTRA_LOCAL_ONLY, false)
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_PICK_SKY_PHOTO)
        } catch (t: Throwable) {
            pendingSkyResult = null
            pendingSkyDestDir = null
            result.error("PICKER_FAILED", t.message ?: "Unable to open sky photo picker.", null)
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        return when (requestCode) {
            REQ_PICK_GLB -> {
                handleGlbResult(resultCode, data)
                true
            }
            REQ_PICK_SKY_PHOTO -> {
                handleSkyPhotoResult(resultCode, data)
                true
            }
            else -> false
        }
    }

    private fun handleGlbResult(resultCode: Int, data: Intent?) {
        val res = pendingGlbResult ?: return
        val destDir = pendingGlbDestDir
        pendingGlbResult = null
        pendingGlbDestDir = null

        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null || destDir == null) {
            res.success(null)
            return
        }

        val displayName = queryDisplayName(uri) ?: "imported_world.glb"
        val declaredSize = querySizeBytes(uri)
        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (_: Throwable) {
            // Non-persistable providers still allow reading inside the current grant window.
        }

        executor.execute {
            val tmpFile = File(destDir, "world.${System.nanoTime()}.tmp")
            val finalFile = File(destDir, "world.glb")
            try {
                val statFs = StatFs(destDir.absolutePath)
                val availBytes = statFs.availableBytes
                if (declaredSize != null && declaredSize > 0L &&
                    availBytes - declaredSize < MIN_FREE_HEADROOM_BYTES
                ) {
                    mainHandler.post {
                        res.error(
                            "LOW_STORAGE",
                            "Not enough storage headroom to import $displayName (${declaredSize / (1024L * 1024L)} MB).",
                            null
                        )
                    }
                    return@execute
                }

                val input = activity.contentResolver.openInputStream(uri)
                    ?: throw IllegalStateException("Cannot open selected file stream.")
                var totalRead = 0L
                val header = ByteArray(12)
                var headerRead = 0

                input.use { stream ->
                    FileOutputStream(tmpFile).use { out ->
                        val buf = ByteArray(128 * 1024)
                        while (true) {
                            val n = stream.read(buf)
                            if (n <= 0) break
                            if (headerRead < 12) {
                                val take = minOf(12 - headerRead, n)
                                System.arraycopy(buf, 0, header, headerRead, take)
                                headerRead += take
                            }
                            out.write(buf, 0, n)
                            totalRead += n
                        }
                        out.fd.sync()
                    }
                }

                if (headerRead < 12 || totalRead < 20L) {
                    tmpFile.delete()
                    mainHandler.post {
                        res.error("INVALID_GLB", "Selected file is too small to be a valid glTF 2.0 (.glb) binary.", null)
                    }
                    return@execute
                }

                val magicOk = header[0] == 0x67.toByte() &&
                    header[1] == 0x6C.toByte() &&
                    header[2] == 0x54.toByte() &&
                    header[3] == 0x46.toByte()
                val version = ByteBuffer.wrap(header, 4, 4).order(ByteOrder.LITTLE_ENDIAN).int
                if (!magicOk || version != 2) {
                    tmpFile.delete()
                    mainHandler.post {
                        res.error(
                            "INVALID_GLB",
                            "Expected a binary glTF 2.0 (.glb) file (found magicOk=$magicOk, version=$version). Export from Blender/Poly Haven/TRELLIS.2 as .glb.",
                            null
                        )
                    }
                    return@execute
                }

                if (!tmpFile.renameTo(finalFile)) {
                    tmpFile.copyTo(finalFile, overwrite = true)
                    tmpFile.delete()
                }
                mainHandler.post {
                    res.success(
                        mapOf(
                            "ok" to true,
                            "path" to finalFile.absolutePath,
                            "fileName" to displayName,
                            "sizeBytes" to totalRead,
                            "gltfVersion" to version
                        )
                    )
                }
            } catch (t: Throwable) {
                tmpFile.delete()
                mainHandler.post {
                    res.error("GLB_IMPORT_FAILED", t.message ?: "Failed to import .glb asset.", null)
                }
            }
        }
    }

    private fun handleSkyPhotoResult(resultCode: Int, data: Intent?) {
        val res = pendingSkyResult ?: return
        val destDir = pendingSkyDestDir
        pendingSkyResult = null
        pendingSkyDestDir = null

        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null || destDir == null) {
            res.success(null)
            return
        }

        val displayName = queryDisplayName(uri) ?: "sky_env.jpg"
        // Copy bytes into temp file while the provider URI grant is fresh.
        val pickedTmp = File(activity.cacheDir, "sky_pick_${System.currentTimeMillis()}.tmp")
        val copied = try {
            activity.contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(pickedTmp).use { out ->
                    val buf = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        out.write(buf, 0, n)
                        total += n
                    }
                    total > 0L
                }
            } ?: false
        } catch (t: Throwable) {
            pickedTmp.delete()
            res.error("SKY_IMPORT_FAILED", t.message ?: "Cannot read selected sky photo.", null)
            return
        }

        if (!copied) {
            pickedTmp.delete()
            res.error("SKY_IMPORT_FAILED", "Cannot read selected sky photo from this provider.", null)
            return
        }

        executor.execute {
            val tmpOut = File(destDir, "sky_env.${System.nanoTime()}.tmp")
            val finalOut = File(destDir, "sky_env.jpg")
            try {
                val decoded = decodeBoundedBitmap(pickedTmp)
                    ?: throw IllegalStateException("Could not decode image file.")
                val scale = minOf(
                    MAX_SKY_WIDTH.toFloat() / decoded.width.coerceAtLeast(1),
                    MAX_SKY_HEIGHT.toFloat() / decoded.height.coerceAtLeast(1),
                    1.0f
                )
                val scaled = if (scale < 0.999f) {
                    Bitmap.createScaledBitmap(
                        decoded,
                        max(1, (decoded.width * scale).roundToInt()),
                        max(1, (decoded.height * scale).roundToInt()),
                        true
                    )
                } else {
                    decoded
                }

                FileOutputStream(tmpOut).use { fos ->
                    scaled.compress(Bitmap.CompressFormat.JPEG, 92, fos)
                    fos.fd.sync()
                }
                val outW = scaled.width
                val outH = scaled.height
                if (scaled !== decoded) scaled.recycle()
                decoded.recycle()

                if (!tmpOut.renameTo(finalOut)) {
                    tmpOut.copyTo(finalOut, overwrite = true)
                    tmpOut.delete()
                }

                mainHandler.post {
                    res.success(
                        mapOf(
                            "ok" to true,
                            "path" to finalOut.absolutePath,
                            "fileName" to displayName,
                            "width" to outW,
                            "height" to outH
                        )
                    )
                }
            } catch (t: Throwable) {
                tmpOut.delete()
                mainHandler.post {
                    res.error("SKY_IMPORT_FAILED", t.message ?: "Failed to process sky photo.", null)
                }
            } finally {
                pickedTmp.delete()
            }
        }
    }

    private fun decodeBoundedBitmap(file: File): Bitmap? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val source = ImageDecoder.createSource(file)
                ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    val w = info.size.width
                    val h = info.size.height
                    val longest = max(w, h)
                    if (longest > MAX_SKY_WIDTH * 2) {
                        val factor = max(1, longest / MAX_SKY_WIDTH)
                        decoder.setTargetSampleSize(factor)
                    }
                }
            } catch (_: Throwable) {
                decodeBitmapFactory(file)
            }
        } else {
            decodeBitmapFactory(file)
        }
    }

    private fun decodeBitmapFactory(file: File): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (max(bounds.outWidth / sample, bounds.outHeight / sample) > MAX_SKY_WIDTH * 2) {
            sample *= 2
        }
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return BitmapFactory.decodeFile(file.absolutePath, opts)
    }

    fun shutdown() {
        executor.shutdownNow()
    }
}
