package com.lokara.studio

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.math.min

/**
 * Native zero-permission profile avatar picker using ACTION_OPEN_DOCUMENT.
 * Decodes, center-crops square, resizes to max 512x512 JPEG off the UI thread,
 * and saves atomically to `filesDir/lokara_data/profile/avatar.jpg`.
 */
class LokaraProfileBridge(private val activity: Activity) {
    companion object {
        const val REQ_PICK_AVATAR = 4910
        private const val TARGET_SIZE = 512
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingResult: MethodChannel.Result? = null

    private fun avatarFile(): File {
        val dir = File(activity.filesDir, "lokara_data/profile").apply { mkdirs() }
        return File(dir, "avatar.jpg")
    }

    fun startPickAvatar(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Avatar picker is already open.", null)
            return
        }
        pendingResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
                putExtra(Intent.EXTRA_LOCAL_ONLY, false)
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_PICK_AVATAR)
        } catch (t: Throwable) {
            pendingResult = null
            result.error("PICKER_FAILED", t.message ?: "Unable to open photo picker.", null)
        }
    }

    fun removeAvatar(): Boolean {
        return try {
            val f = avatarFile()
            if (f.exists()) f.delete() else true
        } catch (_: Throwable) {
            false
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_PICK_AVATAR) return false
        val res = pendingResult ?: return true
        pendingResult = null

        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            res.success(null)
            return true
        }

        executor.execute {
            try {
                val savedPath = decodeCropAndSave(uri)
                mainHandler.post { res.success(savedPath) }
            } catch (t: Throwable) {
                mainHandler.post {
                    res.error("AVATAR_SAVE_FAILED", t.message ?: "Failed to save profile photo.", null)
                }
            }
        }
        return true
    }

    private fun decodeCropAndSave(uri: Uri): String {
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        activity.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, boundsOpts)
        } ?: throw IllegalStateException("Cannot read selected image.")

        val srcW = boundsOpts.outWidth
        val srcH = boundsOpts.outHeight
        if (srcW <= 0 || srcH <= 0) {
            throw IllegalStateException("Selected file is not a valid image.")
        }

        var sample = 1
        while ((srcW / sample) > TARGET_SIZE * 2 && (srcH / sample) > TARGET_SIZE * 2) {
            sample *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sample }
        val raw = activity.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, decodeOpts)
        } ?: throw IllegalStateException("Cannot decode selected image.")

        val side = min(raw.width, raw.height)
        val x = (raw.width - side) / 2
        val y = (raw.height - side) / 2
        val square = Bitmap.createBitmap(raw, x, y, side, side)
        if (square != raw) raw.recycle()

        val scaled = if (side != TARGET_SIZE) {
            val s = Bitmap.createScaledBitmap(square, TARGET_SIZE, TARGET_SIZE, true)
            square.recycle()
            s
        } else {
            square
        }

        val outFile = avatarFile()
        val tmpFile = File(outFile.parentFile, "${outFile.name}.tmp")
        try {
            FileOutputStream(tmpFile).use { fos ->
                if (!scaled.compress(Bitmap.CompressFormat.JPEG, 88, fos)) {
                    throw IllegalStateException("Failed to compress avatar JPEG.")
                }
                fos.flush()
            }
            if (outFile.exists()) outFile.delete()
            if (!tmpFile.renameTo(outFile)) {
                tmpFile.copyTo(outFile, overwrite = true)
                tmpFile.delete()
            }
        } finally {
            scaled.recycle()
        }
        return outFile.absolutePath
    }

    fun shutdown() {
        executor.shutdownNow()
    }
}
