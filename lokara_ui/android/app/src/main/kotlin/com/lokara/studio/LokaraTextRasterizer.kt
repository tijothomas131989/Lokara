package com.lokara.studio

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import java.io.File
import java.io.FileOutputStream

/**
 * Shared native Unicode/RTL text rasterizer using Android's HarfBuzz-backed
 * StaticLayout + Typeface.createFromFile(fontPath).
 *
 * Used identically by:
 * - 3D World Text / Signs / Billboards (`LokaraFilamentViewportPlugin`)
 * - Exported Video Subtitles & Title Cards (`LokaraMediaCodecExporter`)
 */
object LokaraTextRasterizer {
    fun loadTypeface(fontPath: String?): Typeface {
        if (!fontPath.isNullOrBlank()) {
            val f = File(fontPath)
            if (f.exists() && f.length() > 1024L) {
                try {
                    return Typeface.createFromFile(f)
                } catch (_: Throwable) {
                }
            }
        }
        return Typeface.DEFAULT
    }

    fun rasterizeTextBitmap(
        text: String,
        fontPath: String?,
        fontSizePx: Float,
        textColorArgb: Int = Color.WHITE,
        shadowColorArgb: Int = Color.argb(190, 0, 0, 0),
        maxWidthPx: Int = 1024,
        rtl: Boolean = false
    ): Bitmap {
        val safeText = text.ifEmpty { " " }
        val tp = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            typeface = loadTypeface(fontPath)
            textSize = fontSizePx.coerceIn(12f, 220f)
            color = textColorArgb
            setShadowLayer(4f, 0f, 2f, shadowColorArgb)
        }
        val width = maxWidthPx.coerceIn(64, 2048)
        val layout = StaticLayout.Builder
            .obtain(safeText, 0, safeText.length, tp, width)
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .setLineSpacing(4f, 1.15f)
            .setIncludePad(true)
            .setTextDirection(
                if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.FIRSTSTRONG_LTR
            )
            .build()

        val height = (layout.height + 24).coerceIn(32, 1024)
        val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        canvas.drawColor(Color.TRANSPARENT)
        canvas.save()
        canvas.translate(0f, 12f)
        layout.draw(canvas)
        canvas.restore()
        return bmp
    }

    fun rasterizeToPngFile(
        text: String,
        fontPath: String?,
        outputPath: String,
        fontSizePx: Float,
        textColorArgb: Int = Color.WHITE,
        maxWidthPx: Int = 1024,
        rtl: Boolean = false
    ): Map<String, Any> {
        val bmp = rasterizeTextBitmap(
            text = text,
            fontPath = fontPath,
            fontSizePx = fontSizePx,
            textColorArgb = textColorArgb,
            maxWidthPx = maxWidthPx,
            rtl = rtl
        )
        return try {
            val out = File(outputPath)
            out.parentFile?.mkdirs()
            val tmp = File(out.parentFile, "${out.name}.tmp")
            FileOutputStream(tmp).use { fos ->
                bmp.compress(Bitmap.CompressFormat.PNG, 100, fos)
                fos.flush()
            }
            if (out.exists()) out.delete()
            if (!tmp.renameTo(out)) {
                tmp.copyTo(out, overwrite = true)
                tmp.delete()
            }
            mapOf(
                "ok" to true,
                "path" to out.absolutePath,
                "width" to bmp.width,
                "height" to bmp.height
            )
        } finally {
            bmp.recycle()
        }
    }
}
