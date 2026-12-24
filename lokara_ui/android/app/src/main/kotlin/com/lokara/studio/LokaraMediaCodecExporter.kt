package com.lokara.studio

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLExt
import android.opengl.GLES20
import android.opengl.GLUtils
import android.os.Build
import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Hardware-accelerated Android MediaCodec H.264/MP4 video export pipeline
 * executing strictly on a background executor with codec probing (Phase 0.2.6),
 * real EGL surface frame encoding, cancellation, and clean resource cleanup.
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
            "probeCapabilities" -> {
                executor.execute {
                    try {
                        result.success(probeAvcEncoders())
                    } catch (t: Throwable) {
                        result.error("PROBE_FAILED", t.message ?: "MediaCodec probe failed", null)
                    }
                }
            }
            "startExport" -> {
                val outputPath = call.argument<String>("outputPath")
                val width = (call.argument<Int>("width") ?: 1280).coerceIn(320, 1920)
                val height = (call.argument<Int>("height") ?: 720).coerceIn(240, 1080)
                val fps = (call.argument<Int>("fps") ?: 30).coerceIn(15, 60)
                val durationSec = (call.argument<Double>("durationSeconds") ?: 1.0).coerceIn(0.5, 10.0)
                val subtitleText = call.argument<String>("subtitleText")
                val fontPath = call.argument<String>("fontPath")
                val subtitleRtl = call.argument<Boolean>("subtitleRtl") ?: false

                if (outputPath.isNullOrBlank()) {
                    result.error("INVALID_PATH", "outputPath is required", null)
                    return
                }
                cancelled.set(false)
                executor.execute {
                    try {
                        val outFile = encodeSurfaceTestClip(
                            outputPath = outputPath,
                            width = width,
                            height = height,
                            fps = fps,
                            durationSeconds = durationSec,
                            subtitleText = subtitleText,
                            fontPath = fontPath,
                            subtitleRtl = subtitleRtl
                        )
                        result.success(outFile["outputPath"])
                    } catch (t: Throwable) {
                        result.error("EXPORT_FAILED", t.message ?: "MediaCodec export failed", null)
                    }
                }
            }
            "runProbeEncode" -> {
                val outputPath = call.argument<String>("outputPath")
                if (outputPath.isNullOrBlank()) {
                    result.error("INVALID_PATH", "outputPath is required", null)
                    return
                }
                cancelled.set(false)
                executor.execute {
                    try {
                        result.success(encodeSurfaceTestClip(outputPath, 640, 360, 24, 1.0))
                    } catch (t: Throwable) {
                        result.error("PROBE_ENCODE_FAILED", t.message ?: "MediaCodec probe encode failed", null)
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

    private fun probeAvcEncoders(): Map<String, Any> {
        val list = MediaCodecList(MediaCodecList.REGULAR_CODECS)
        val encoders = mutableListOf<String>()
        var hwAvailable = false
        var colorSurfaceSupported = false
        var maxWidth = 0
        var maxHeight = 0

        for (info in list.codecInfos) {
            if (!info.isEncoder) continue
            if (!info.supportedTypes.any { it.equals(MediaFormat.MIMETYPE_VIDEO_AVC, ignoreCase = true) }) {
                continue
            }
            encoders.add(info.name)
            val isHardware = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                info.isHardwareAccelerated
            } else {
                !info.name.startsWith("OMX.google.") && !info.name.startsWith("c2.android.")
            }
            if (isHardware) hwAvailable = true

            val caps = info.getCapabilitiesForType(MediaFormat.MIMETYPE_VIDEO_AVC)
            if (caps.colorFormats.contains(MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)) {
                colorSurfaceSupported = true
            }
            val vc = caps.videoCapabilities
            if (vc != null) {
                if (vc.supportedWidths.upper > maxWidth) maxWidth = vc.supportedWidths.upper
                if (vc.supportedHeights.upper > maxHeight) maxHeight = vc.supportedHeights.upper
            }
        }

        return mapOf(
            "hardwareAvcAvailable" to hwAvailable,
            "colorSurfaceSupported" to colorSurfaceSupported,
            "encoderNames" to encoders,
            "maxWidth" to maxWidth,
            "maxHeight" to maxHeight
        )
    }

    private fun encodeSurfaceTestClip(
        outputPath: String,
        width: Int,
        height: Int,
        fps: Int,
        durationSeconds: Double,
        subtitleText: String? = null,
        fontPath: String? = null,
        subtitleRtl: Boolean = false
    ): Map<String, Any> {
        val target = File(outputPath)
        val tempFile = File("${target.absolutePath}.tmp")
        target.parentFile?.mkdirs()
        if (tempFile.exists()) tempFile.delete()

        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, 2_500_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }

        var codec: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var inputSurface: Surface? = null
        var muxerStarted = false
        var trackIndex = -1
        var framesRendered = 0
        var encoderName = "video/avc"

        val totalFrames = (fps * durationSeconds).toInt().coerceAtLeast(1)

        try {
            codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            encoderName = codec.name
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            inputSurface = codec.createInputSurface()
            codec.start()
            muxer = MediaMuxer(tempFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

            val eglDisp = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            val ver = IntArray(2)
            EGL14.eglInitialize(eglDisp, ver, 0, ver, 1)
            val cfgAttribs = intArrayOf(
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_ALPHA_SIZE, 8,
                0x3142, 1, // EGL_RECORDABLE_ANDROID
                EGL14.EGL_NONE
            )
            val cfgs = arrayOfNulls<android.opengl.EGLConfig>(1)
            val numCfgs = IntArray(1)
            EGL14.eglChooseConfig(eglDisp, cfgAttribs, 0, cfgs, 0, 1, numCfgs, 0)
            val ctx = EGL14.eglCreateContext(
                eglDisp,
                cfgs[0],
                EGL14.EGL_NO_CONTEXT,
                intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE),
                0
            )
            val eglSurf = EGL14.eglCreateWindowSurface(
                eglDisp,
                cfgs[0],
                inputSurface,
                intArrayOf(EGL14.EGL_NONE),
                0
            )
            EGL14.eglMakeCurrent(eglDisp, eglSurf, eglSurf, ctx)

            val overlay = if (!subtitleText.isNullOrBlank()) {
                SubtitleOverlayRenderer.create(subtitleText, fontPath, width, height, subtitleRtl)
            } else null

            val bufferInfo = MediaCodec.BufferInfo()
            try {
                for (i in 0 until totalFrames) {
                    if (cancelled.get()) break
                    val t = i.toFloat() / totalFrames.toFloat()
                    GLES20.glViewport(0, 0, width, height)
                    GLES20.glClearColor(0.08f + 0.35f * t, 0.22f + 0.28f * (1f - t), 0.45f + 0.20f * t, 1.0f)
                    GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
                    overlay?.draw()
                    val ptsNs = i.toLong() * (1_000_000_000L / fps.toLong())
                    EGLExt.eglPresentationTimeANDROID(eglDisp, eglSurf, ptsNs)
                    EGL14.eglSwapBuffers(eglDisp, eglSurf)
                    framesRendered++
                    drainEncoder(codec, muxer, bufferInfo, false, trackIndex, muxerStarted).also {
                        trackIndex = it.first
                        muxerStarted = it.second
                    }
                }
                codec.signalEndOfInputStream()
                drainEncoder(codec, muxer, bufferInfo, true, trackIndex, muxerStarted).also {
                    trackIndex = it.first
                    muxerStarted = it.second
                }
            } finally {
                overlay?.release()
                EGL14.eglMakeCurrent(eglDisp, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                EGL14.eglDestroySurface(eglDisp, eglSurf)
                EGL14.eglDestroyContext(eglDisp, ctx)
                EGL14.eglTerminate(eglDisp)
            }
        } finally {
            try { codec?.stop() } catch (_: Throwable) {}
            codec?.release()
            inputSurface?.release()
            try {
                if (muxerStarted) muxer?.stop()
            } catch (_: Throwable) {}
            try { muxer?.release() } catch (_: Throwable) {}
        }

        if (cancelled.get()) {
            tempFile.delete()
            throw IllegalStateException("Export cancelled")
        }
        if (target.exists()) target.delete()
        if (!tempFile.renameTo(target)) {
            throw IllegalStateException("Failed to finalize MP4 file at ${target.absolutePath}")
        }
        return mapOf(
            "outputPath" to target.absolutePath,
            "bytes" to target.length(),
            "framesEncoded" to framesRendered,
            "encoderName" to encoderName
        )
    }

    private fun drainEncoder(
        codec: MediaCodec,
        muxer: MediaMuxer,
        bufferInfo: MediaCodec.BufferInfo,
        endOfStream: Boolean,
        initialTrack: Int,
        initialStarted: Boolean
    ): Pair<Int, Boolean> {
        var trackIndex = initialTrack
        var muxerStarted = initialStarted
        val timeoutUs = if (endOfStream) 10_000L else 0L

        while (true) {
            val idx = codec.dequeueOutputBuffer(bufferInfo, timeoutUs)
            if (idx == MediaCodec.INFO_TRY_AGAIN_LATER) {
                if (!endOfStream) break
            } else if (idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                if (!muxerStarted) {
                    trackIndex = muxer.addTrack(codec.outputFormat)
                    muxer.start()
                    muxerStarted = true
                }
            } else if (idx >= 0) {
                val encodedData = codec.getOutputBuffer(idx)
                if (encodedData != null && bufferInfo.size > 0 && muxerStarted) {
                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                        encodedData.position(bufferInfo.offset)
                        encodedData.limit(bufferInfo.offset + bufferInfo.size)
                        muxer.writeSampleData(trackIndex, encodedData, bufferInfo)
                    }
                }
                val isEos = (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0
                codec.releaseOutputBuffer(idx, false)
                if (isEos) break
            }
        }
        return Pair(trackIndex, muxerStarted)
    }

    fun shutdown() {
        cancelled.set(true)
        executor.shutdownNow()
    }
}

private class SubtitleOverlayRenderer private constructor(
    private val program: Int,
    private val textureId: Int,
    private val posHandle: Int,
    private val uvHandle: Int,
    private val texHandle: Int,
    private val verts: FloatBuffer,
    private val uvs: FloatBuffer
) {
    companion object {
        private const val VERT_SHADER = """
            attribute vec2 aPos;
            attribute vec2 aUv;
            varying vec2 vUv;
            void main() {
                gl_Position = vec4(aPos, 0.0, 1.0);
                vUv = aUv;
            }
        """
        private const val FRAG_SHADER = """
            precision mediump float;
            varying vec2 vUv;
            uniform sampler2D uTex;
            void main() {
                gl_FragColor = texture2D(uTex, vUv);
            }
        """

        fun create(
            text: String,
            fontPath: String?,
            frameWidth: Int,
            frameHeight: Int,
            rtl: Boolean
        ): SubtitleOverlayRenderer? {
            return try {
                val bmp = LokaraTextRasterizer.rasterizeTextBitmap(
                    text = text,
                    fontPath = fontPath,
                    fontSizePx = (frameHeight * 0.052f).coerceIn(22f, 68f),
                    maxWidthPx = (frameWidth * 0.88f).toInt().coerceIn(256, 1600),
                    rtl = rtl
                )
                val vShader = compileShader(GLES20.GL_VERTEX_SHADER, VERT_SHADER)
                val fShader = compileShader(GLES20.GL_FRAGMENT_SHADER, FRAG_SHADER)
                val prog = GLES20.glCreateProgram()
                GLES20.glAttachShader(prog, vShader)
                GLES20.glAttachShader(prog, fShader)
                GLES20.glLinkProgram(prog)
                GLES20.glDeleteShader(vShader)
                GLES20.glDeleteShader(fShader)

                val texIds = IntArray(1)
                GLES20.glGenTextures(1, texIds, 0)
                val texId = texIds[0]
                GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, texId)
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
                GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bmp, 0)

                val halfW = (bmp.width.toFloat() / frameWidth.toFloat()).coerceIn(0.1f, 0.92f)
                val hNdc = ((bmp.height.toFloat() / frameHeight.toFloat()) * 2.0f).coerceIn(0.08f, 0.45f)
                bmp.recycle()

                val bottom = -0.84f
                val top = bottom + hNdc
                val quad = floatArrayOf(
                    -halfW, bottom,
                     halfW, bottom,
                    -halfW, top,
                     halfW, top
                )
                val texCoords = floatArrayOf(
                    0f, 1f,
                    1f, 1f,
                    0f, 0f,
                    1f, 0f
                )
                val vb = ByteBuffer.allocateDirect(quad.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply {
                    put(quad); position(0)
                }
                val ub = ByteBuffer.allocateDirect(texCoords.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply {
                    put(texCoords); position(0)
                }
                SubtitleOverlayRenderer(
                    program = prog,
                    textureId = texId,
                    posHandle = GLES20.glGetAttribLocation(prog, "aPos"),
                    uvHandle = GLES20.glGetAttribLocation(prog, "aUv"),
                    texHandle = GLES20.glGetUniformLocation(prog, "uTex"),
                    verts = vb,
                    uvs = ub
                )
            } catch (_: Throwable) {
                null
            }
        }

        private fun compileShader(type: Int, src: String): Int {
            val s = GLES20.glCreateShader(type)
            GLES20.glShaderSource(s, src)
            GLES20.glCompileShader(s)
            return s
        }
    }

    fun draw() {
        GLES20.glEnable(GLES20.GL_BLEND)
        GLES20.glBlendFunc(GLES20.GL_SRC_ALPHA, GLES20.GL_ONE_MINUS_SRC_ALPHA)
        GLES20.glUseProgram(program)
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, textureId)
        GLES20.glUniform1i(texHandle, 0)
        GLES20.glEnableVertexAttribArray(posHandle)
        GLES20.glVertexAttribPointer(posHandle, 2, GLES20.GL_FLOAT, false, 0, verts)
        GLES20.glEnableVertexAttribArray(uvHandle)
        GLES20.glVertexAttribPointer(uvHandle, 2, GLES20.GL_FLOAT, false, 0, uvs)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(posHandle)
        GLES20.glDisableVertexAttribArray(uvHandle)
        GLES20.glDisable(GLES20.GL_BLEND)
    }

    fun release() {
        GLES20.glDeleteTextures(1, intArrayOf(textureId), 0)
        GLES20.glDeleteProgram(program)
    }
}
