package com.lokara.studio

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.math.min

/**
 * Native zero-permission profile avatar picker using ACTION_OPEN_DOCUMENT.
 * Copies the picked stream once into cache while the grant is fresh, applies
 * EXIF orientation, center-crops square, resizes to max 512x512 JPEG off the
 * UI thread, and saves atomically to `filesDir/lokara_data/profile/avatar.jpg`.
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
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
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

        // Copy picked image bytes into local cache BEFORE async decode so temporary
        // provider URI grants (Samsung Gallery, Google Photos, cloud docs) never expire mid-read.
        val pickedTmp = File(activity.cacheDir, "avatar_pick_${System.currentTimeMillis()}.tmp")
        val copied = try {
            copyUriToTempFile(uri, pickedTmp)
        } catch (t: Throwable) {
            pickedTmp.delete()
            res.error("AVATAR_SAVE_FAILED", t.message ?: "Cannot read selected image.", null)
            return true
        }
        if (!copied || !pickedTmp.exists() || pickedTmp.length() == 0L) {
            pickedTmp.delete()
            res.error("AVATAR_SAVE_FAILED", "Cannot read selected image from this gallery provider.", null)
            return true
        }

        executor.execute {
            try {
                val savedPath = decodeCropAndSave(pickedTmp)
                mainHandler.post { res.success(savedPath) }
            } catch (t: Throwable) {
                mainHandler.post {
                    res.error("AVATAR_SAVE_FAILED", t.message ?: "Failed to save profile photo.", null)
                }
            } finally {
                try {
                    pickedTmp.delete()
                } catch (_: Throwable) {
                }
            }
        }
        return true
    }

    private fun copyUriToTempFile(uri: Uri, dest: File): Boolean {
        val streamCopied = try {
            activity.contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(dest).use { out ->
                    input.copyTo(out, bufferSize = 64 * 1024)
                    out.flush()
                }
                true
            } ?: false
        } catch (_: Throwable) {
            false
        }
        if (streamCopied && dest.length() > 0L) return true

        // Fallback via FileDescriptor for providers that disallow openInputStream directly
        return try {
            activity.contentResolver.openFileDescriptor(uri, "r")?.use { pfd ->
                FileInputStream(pfd.fileDescriptor).use { input ->
                    FileOutputStream(dest).use { out ->
                        input.copyTo(out, bufferSize = 64 * 1024)
                        out.flush()
                    }
                }
                dest.length() > 0L
            } ?: false
        } catch (_: Throwable) {
            false
        }
    }

    private fun decodeCropAndSave(srcFile: File): String {
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(srcFile.absolutePath, boundsOpts)

        var raw: Bitmap? = null
        val srcW = boundsOpts.outWidth
        val srcH = boundsOpts.outHeight
        if (srcW > 0 && srcH > 0) {
            var sample = 1
            while ((srcW / sample) > TARGET_SIZE * 2 && (srcH / sample) > TARGET_SIZE * 2) {
                sample *= 2
            }
            val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sample }
            raw = BitmapFactory.decodeFile(srcFile.absolutePath, decodeOpts)
        }

        // Fallback to ImageDecoder on API 28+ (handles HEIC/AVIF/WebP camera photos cleanly)
        if (raw == null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val source = ImageDecoder.createSource(srcFile)
            raw = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val maxDim = info.size.width.coerceAtLeast(info.size.height)
                if (maxDim > TARGET_SIZE * 2) {
                    val scale = (TARGET_SIZE * 2).toFloat() / maxDim.toFloat()
                    decoder.setTargetSize(
                        (info.size.width * scale).toInt().coerceAtLeast(1),
                        (info.size.height * scale).toInt().coerceAtLeast(1)
                    )
                }
            }
        }

        val decoded = raw ?: throw IllegalStateException("Selected file could not be decoded as an image.")
        val rotated = applyExifOrientation(srcFile, decoded)

        val side = min(rotated.width, rotated.height)
        val x = (rotated.width - side) / 2
        val y = (rotated.height - side) / 2
        val square = Bitmap.createBitmap(rotated, x, y, side, side)
        if (square != rotated) rotated.recycle()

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

    private fun applyExifOrientation(srcFile: File, bmp: Bitmap): Bitmap {
        return try {
            val exif = ExifInterface(srcFile.absolutePath)
            val orientation = exif.getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
            val matrix = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.preScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.preScale(1f, -1f)
                else -> return bmp
            }
            val out = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, matrix, true)
            if (out != bmp) bmp.recycle()
            out
        } catch (_: Throwable) {
            bmp
        }
    }

    fun shutdown() {
        executor.shutdownNow()
    }
}
