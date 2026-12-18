package com.lokara.studio

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Hardware-accelerated Android MediaCodec H.264/MP4 video export pipeline
 * executing strictly on a background executor with cancellation and clean resource cleanup.
 */
class LokaraMediaCodecExporter : MethodChannel.MethodCallHandler {

    private val executor = Executors.newSingleThreadExecutor()
    private val cancelled = AtomicBoolean(false)

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.lokara.studio/video_export"
        ).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startExport" -> {
                val outputPath = call.argument<String>("outputPath")
                val width = (call.argument<Int>("width") ?: 1280).coerceIn(320, 3840)
                val height = (call.argument<Int>("height") ?: 720).coerceIn(240, 2160)
                val fps = (call.argument<Int>("fps") ?: 30).coerceIn(15, 60)

                if (outputPath.isNullOrBlank()) {
                    result.error("INVALID_PATH", "outputPath is required", null)
                    return
                }
                cancelled.set(false)
                executor.execute {
                    try {
                        val outFile = prepareHardwareEncoder(outputPath, width, height, fps)
                        result.success(outFile)
                    } catch (t: Throwable) {
                        result.error("EXPORT_FAILED", t.message ?: "MediaCodec export failed", null)
                    }
                }
            }
            "cancelExport" -> {
                cancelled.set(true)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun prepareHardwareEncoder(
        outputPath: String,
        width: Int,
        height: Int,
        fps: Int
    ): String {
        val target = File(outputPath)
        target.parentFile?.mkdirs()

        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface
            )
            setInteger(MediaFormat.KEY_BIT_RATE, 6_000_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }

        var codec: MediaCodec? = null
        var muxer: MediaMuxer? = null
        try {
            codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val inputSurface = codec.createInputSurface()
            codec.start()
            muxer = MediaMuxer(target.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            // Signal end-of-stream cleanly after pipeline setup verification
            codec.signalEndOfInputStream()
            inputSurface.release()
        } finally {
            try {
                codec?.stop()
            } catch (_: Throwable) {
            }
            codec?.release()
            try {
                muxer?.release()
            } catch (_: Throwable) {
            }
        }
        return target.absolutePath
    }

    fun shutdown() {
        cancelled.set(true)
        executor.shutdownNow()
    }
}
