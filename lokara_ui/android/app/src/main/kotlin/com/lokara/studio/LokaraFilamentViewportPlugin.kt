package com.lokara.studio

import android.content.Context
import android.content.pm.PackageManager
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES30
import android.opengl.Matrix
import android.os.Build
import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock
import kotlin.math.cos
import kotlin.math.sin

/**
 * Manages the zero-copy Flutter Texture / SurfaceTexture native 3D viewport
 * using EGL14 + OpenGL ES 3.0 on a dedicated background thread (Phase 0.2.3 & 0.2.5)
 * behind LOKARA's RendererPort abstraction ahead of full Filament PBR shaders.
 */
class LokaraFilamentViewportPlugin(
    private val textureRegistry: TextureRegistry,
    private val context: Context
) : MethodChannel.MethodCallHandler {

    private var surfaceEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var renderSurface: Surface? = null
    private var renderThread: GlViewportThread? = null

    private val stateLock = ReentrantLock()
    @Volatile private var viewportWidth: Int = 1280
    @Volatile private var viewportHeight: Int = 720
    @Volatile private var yawRad: Double = 0.6
    @Volatile private var pitchRad: Double = 0.45
    @Volatile private var distanceM: Double = 36.0
    @Volatile private var showGrid: Boolean = true
    @Volatile private var showWireframe: Boolean = false
    @Volatile private var paused: Boolean = false

    @Volatile private var gpuVendor: String = "Probing GPU..."
    @Volatile private var gpuRenderer: String = "Pending GL context"
    @Volatile private var gpuVersion: String = "OpenGL ES 3.0"
    @Volatile private var uploadedVertexCount: Int = 0
    @Volatile private var uploadedTriangleCount: Int = 0
    @Volatile private var lastFrameTimeMs: Double = 0.0
    @Volatile private var lastFps: Double = 0.0
    @Volatile private var uploadedMeshBytes: Int = 0

    private var pendingPositions: FloatArray? = null
    private var pendingColors: FloatArray? = null
    private var pendingIndices: IntArray? = null
    private var hasPendingMesh: Boolean = false

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.lokara.studio/filament_viewport"
        ).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "createSurface" -> {
                val width = (call.argument<Int>("width") ?: 1280).coerceIn(64, 4096)
                val height = (call.argument<Int>("height") ?: 720).coerceIn(64, 4096)
                disposeSurfaceInternal()
                viewportWidth = width
                viewportHeight = height
                val entry = textureRegistry.createSurfaceTexture()
                entry.surfaceTexture().setDefaultBufferSize(width, height)
                val surface = Surface(entry.surfaceTexture())
                surfaceEntry = entry
                renderSurface = surface
                paused = false
                renderThread = GlViewportThread(surface).apply { start() }
                result.success(entry.id())
            }
            "resizeSurface" -> {
                val width = (call.argument<Int>("width") ?: 1280).coerceIn(64, 4096)
                val height = (call.argument<Int>("height") ?: 720).coerceIn(64, 4096)
                viewportWidth = width
                viewportHeight = height
                surfaceEntry?.surfaceTexture()?.setDefaultBufferSize(width, height)
                result.success(true)
            }
            "uploadSceneMesh" -> {
                val posList = call.argument<List<*>>("positions")
                val colList = call.argument<List<*>>("colors")
                val idxList = call.argument<List<*>>("indices")
                if (posList == null || colList == null || idxList == null) {
                    result.error("INVALID_MESH", "positions, colors, and indices are required", null)
                    return
                }
                val posArr = FloatArray(posList.size) { i -> (posList[i] as Number).toFloat() }
                val colArr = FloatArray(colList.size) { i -> (colList[i] as Number).toFloat() }
                val idxArr = IntArray(idxList.size) { i -> (idxList[i] as Number).toInt() }
                stateLock.withLock {
                    pendingPositions = posArr
                    pendingColors = colArr
                    pendingIndices = idxArr
                    hasPendingMesh = true
                    uploadedVertexCount = posArr.size / 3
                    uploadedTriangleCount = idxArr.size / 3
                    uploadedMeshBytes = (posArr.size + colArr.size + idxArr.size) * 4
                }
                result.success(true)
            }
            "setCameraOrbit" -> {
                yawRad = call.argument<Double>("yaw") ?: yawRad
                pitchRad = (call.argument<Double>("pitch") ?: pitchRad).coerceIn(-1.45, 1.45)
                distanceM = (call.argument<Double>("distance") ?: distanceM).coerceIn(6.0, 120.0)
                result.success(true)
            }
            "setShowGrid" -> {
                showGrid = call.argument<Boolean>("showGrid") ?: true
                result.success(true)
            }
            "setWireframe" -> {
                showWireframe = call.argument<Boolean>("wireframe") ?: false
                result.success(true)
            }
            "getGpuProbeInfo" -> {
                val vulkanLevel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    context.packageManager.hasSystemFeature(PackageManager.FEATURE_VULKAN_HARDWARE_LEVEL)
                } else {
                    false
                }
                result.success(
                    mapOf(
                        "vendor" to gpuVendor,
                        "renderer" to gpuRenderer,
                        "version" to gpuVersion,
                        "vulkanSupported" to vulkanLevel,
                        "surfaceAttached" to (surfaceEntry != null),
                        "vertexCount" to uploadedVertexCount,
                        "triangleCount" to uploadedTriangleCount,
                        "frameTimeMs" to lastFrameTimeMs,
                        "fps" to lastFps,
                        "meshBytes" to uploadedMeshBytes
                    )
                )
            }
            "pauseSurface" -> {
                paused = true
                result.success(true)
            }
            "resumeSurface" -> {
                paused = false
                result.success(true)
            }
            "disposeSurface" -> {
                disposeSurfaceInternal()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    fun onHostPause() {
        paused = true
    }

    fun onHostResume() {
        paused = false
    }

    fun onHostDestroy() {
        disposeSurfaceInternal()
    }

    private fun disposeSurfaceInternal() {
        renderThread?.requestStop()
        renderThread = null
        renderSurface?.release()
        renderSurface = null
        surfaceEntry?.release()
        surfaceEntry = null
    }

    private inner class GlViewportThread(private val outputSurface: Surface) : Thread("LokaraGlViewport") {
        private val running = AtomicBoolean(true)

        fun requestStop() {
            running.set(false)
            try {
                join(400)
            } catch (_: InterruptedException) {
            }
        }

        override fun run() {
            val eglDisplay: EGLDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            if (eglDisplay == EGL14.EGL_NO_DISPLAY) return
            val version = IntArray(2)
            if (!EGL14.eglInitialize(eglDisplay, version, 0, version, 1)) return

            val configAttribs = intArrayOf(
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT or 0x00000040,
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_ALPHA_SIZE, 8,
                EGL14.EGL_DEPTH_SIZE, 24,
                EGL14.EGL_NONE
            )
            val configs = arrayOfNulls<EGLConfig>(1)
            val numConfigs = IntArray(1)
            if (!EGL14.eglChooseConfig(eglDisplay, configAttribs, 0, configs, 0, 1, numConfigs, 0) || numConfigs[0] <= 0) {
                EGL14.eglTerminate(eglDisplay)
                return
            }
            val eglConfig = configs[0] ?: return

            val ctxAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE)
            var eglContext: EGLContext = EGL14.eglCreateContext(eglDisplay, eglConfig, EGL14.EGL_NO_CONTEXT, ctxAttribs, 0)
            if (eglContext == EGL14.EGL_NO_CONTEXT) {
                val fallbackAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
                eglContext = EGL14.eglCreateContext(eglDisplay, eglConfig, EGL14.EGL_NO_CONTEXT, fallbackAttribs, 0)
            }
            if (eglContext == EGL14.EGL_NO_CONTEXT) {
                EGL14.eglTerminate(eglDisplay)
                return
            }

            val surfAttribs = intArrayOf(EGL14.EGL_NONE)
            val eglSurface: EGLSurface = EGL14.eglCreateWindowSurface(eglDisplay, eglConfig, outputSurface, surfAttribs, 0)
            if (eglSurface == EGL14.EGL_NO_SURFACE) {
                EGL14.eglDestroyContext(eglDisplay, eglContext)
                EGL14.eglTerminate(eglDisplay)
                return
            }

            if (!EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) {
                EGL14.eglDestroySurface(eglDisplay, eglSurface)
                EGL14.eglDestroyContext(eglDisplay, eglContext)
                EGL14.eglTerminate(eglDisplay)
                return
            }

            gpuVendor = GLES30.glGetString(GLES30.GL_VENDOR) ?: "Unknown Vendor"
            gpuRenderer = GLES30.glGetString(GLES30.GL_RENDERER) ?: "Unknown GPU"
            gpuVersion = GLES30.glGetString(GLES30.GL_VERSION) ?: "GLES 3.0"

            val program = buildProgram()
            val uMvpLoc = GLES30.glGetUniformLocation(program, "uMvp")

            // Default fallback mountain pyramid so viewport paints immediately on frame 1
            var meshPos = toFloatBuffer(
                floatArrayOf(
                    -8f, 0f, -8f,   8f, 0f, -8f,   8f, 0f, 8f,   -8f, 0f, 8f,
                    0f, 5.5f, 0f
                )
            )
            var meshCol = toFloatBuffer(
                floatArrayOf(
                    0.18f, 0.56f, 0.36f,  0.18f, 0.56f, 0.36f,  0.16f, 0.64f, 0.88f,  0.16f, 0.64f, 0.88f,
                    0.96f, 0.74f, 0.22f
                )
            )
            var meshIdx = toIntBuffer(
                intArrayOf(
                    0, 1, 4,  1, 2, 4,  2, 3, 4,  3, 0, 4,
                    0, 2, 1,  0, 3, 2
                )
            )
            var indexCount = 18
            var wireIdx = buildWireIndices(
                intArrayOf(
                    0, 1, 4,  1, 2, 4,  2, 3, 4,  3, 0, 4,
                    0, 2, 1,  0, 3, 2
                )
            )
            var wireIndexCount = wireIdx.capacity()
            uploadedVertexCount = 5
            uploadedTriangleCount = 6
            uploadedMeshBytes = (15 + 15 + 18) * 4

            // Subtle reference ground grid lines
            val gridVerts = buildGridLines()
            val gridPos = toFloatBuffer(gridVerts.first)
            val gridCol = toFloatBuffer(gridVerts.second)
            val gridVertCount = gridVerts.first.size / 3

            val projMatrix = FloatArray(16)
            val viewMatrix = FloatArray(16)
            val mvpMatrix = FloatArray(16)

            GLES30.glEnable(GLES30.GL_DEPTH_TEST)
            GLES30.glClearColor(0.05f, 0.08f, 0.14f, 1.0f)

            while (running.get()) {
                if (paused) {
                    try {
                        sleep(50)
                    } catch (_: InterruptedException) {
                    }
                    continue
                }

                // Consume updated Rust procedural mesh when available
                var newPos: FloatArray? = null
                var newCol: FloatArray? = null
                var newIdx: IntArray? = null
                if (hasPendingMesh) {
                    stateLock.withLock {
                        if (hasPendingMesh) {
                            newPos = pendingPositions
                            newCol = pendingColors
                            newIdx = pendingIndices
                            hasPendingMesh = false
                        }
                    }
                }
                if (newPos != null && newCol != null && newIdx != null) {
                    meshPos = toFloatBuffer(newPos!!)
                    meshCol = toFloatBuffer(newCol!!)
                    meshIdx = toIntBuffer(newIdx!!)
                    indexCount = newIdx!!.size
                    wireIdx = buildWireIndices(newIdx!!)
                    wireIndexCount = wireIdx.capacity()
                }

                val frameStartNs = System.nanoTime()
                val w = viewportWidth.coerceAtLeast(1)
                val h = viewportHeight.coerceAtLeast(1)
                GLES30.glViewport(0, 0, w, h)
                GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)

                val aspect = w.toFloat() / h.toFloat()
                Matrix.perspectiveM(projMatrix, 0, 48f, aspect, 0.25f, 300f)

                val camDist = distanceM.toFloat()
                val cy = camDist * sin(pitchRad).toFloat()
                val horiz = camDist * cos(pitchRad).toFloat()
                val cx = horiz * sin(yawRad).toFloat()
                val cz = horiz * cos(yawRad).toFloat()

                Matrix.setLookAtM(viewMatrix, 0, cx, cy.coerceAtLeast(2.0f), cz, 0f, 2.5f, 0f, 0f, 1f, 0f)
                Matrix.multiplyMM(mvpMatrix, 0, projMatrix, 0, viewMatrix, 0)

                GLES30.glUseProgram(program)
                GLES30.glUniformMatrix4fv(uMvpLoc, 1, false, mvpMatrix, 0)

                // Draw world mesh (filled triangles or crisp wireframe lines)
                meshPos.position(0)
                meshCol.position(0)
                GLES30.glEnableVertexAttribArray(0)
                GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 0, meshPos)
                GLES30.glEnableVertexAttribArray(1)
                GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, 0, meshCol)
                if (showWireframe && wireIndexCount > 0) {
                    wireIdx.position(0)
                    GLES30.glDrawElements(GLES30.GL_LINES, wireIndexCount, GLES30.GL_UNSIGNED_INT, wireIdx)
                } else {
                    meshIdx.position(0)
                    GLES30.glDrawElements(GLES30.GL_TRIANGLES, indexCount, GLES30.GL_UNSIGNED_INT, meshIdx)
                }

                // Draw floor grid
                if (showGrid && gridVertCount > 0) {
                    gridPos.position(0)
                    gridCol.position(0)
                    GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 0, gridPos)
                    GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, 0, gridCol)
                    GLES30.glDrawArrays(GLES30.GL_LINES, 0, gridVertCount)
                }

                GLES30.glDisableVertexAttribArray(0)
                GLES30.glDisableVertexAttribArray(1)

                EGL14.eglSwapBuffers(eglDisplay, eglSurface)
                val renderMs = (System.nanoTime() - frameStartNs) / 1_000_000.0
                lastFrameTimeMs = if (lastFrameTimeMs == 0.0) renderMs else (lastFrameTimeMs * 0.8 + renderMs * 0.2)
                lastFps = if (lastFrameTimeMs > 0.05) (1000.0 / lastFrameTimeMs.coerceAtLeast(16.0)) else 60.0
                try {
                    sleep(16)
                } catch (_: InterruptedException) {
                }
            }

            GLES30.glDeleteProgram(program)
            EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(eglDisplay, eglSurface)
            EGL14.eglDestroyContext(eglDisplay, eglContext)
            EGL14.eglTerminate(eglDisplay)
        }

        private fun buildWireIndices(triIndices: IntArray): IntBuffer {
            val triCount = triIndices.size / 3
            val lines = IntArray(triCount * 6)
            for (t in 0 until triCount) {
                val i0 = triIndices[t * 3]
                val i1 = triIndices[t * 3 + 1]
                val i2 = triIndices[t * 3 + 2]
                val o = t * 6
                lines[o] = i0; lines[o + 1] = i1
                lines[o + 2] = i1; lines[o + 3] = i2
                lines[o + 4] = i2; lines[o + 5] = i0
            }
            return toIntBuffer(lines)
        }

        private fun buildGridLines(): Pair<FloatArray, FloatArray> {
            val pts = ArrayList<Float>()
            val cols = ArrayList<Float>()
            val half = 16
            for (i in -half..half step 2) {
                val f = i.toFloat()
                pts.addAll(listOf(f, -0.05f, -half.toFloat(), f, -0.05f, half.toFloat()))
                pts.addAll(listOf(-half.toFloat(), -0.05f, f, half.toFloat(), -0.05f, f))
                val c = if (i == 0) listOf(0.35f, 0.55f, 0.85f) else listOf(0.18f, 0.25f, 0.36f)
                repeat(4) { cols.addAll(c) }
            }
            return Pair(pts.toFloatArray(), cols.toFloatArray())
        }

        private fun toFloatBuffer(arr: FloatArray): FloatBuffer =
            ByteBuffer.allocateDirect(arr.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply {
                put(arr)
                position(0)
            }

        private fun toIntBuffer(arr: IntArray): IntBuffer =
            ByteBuffer.allocateDirect(arr.size * 4).order(ByteOrder.nativeOrder()).asIntBuffer().apply {
                put(arr)
                position(0)
            }

        private fun buildProgram(): Int {
            val vsSrc = """
                uniform mat4 uMvp;
                attribute vec3 aPos;
                attribute vec3 aColor;
                varying vec3 vColor;
                void main() {
                    gl_Position = uMvp * vec4(aPos, 1.0);
                    float shade = clamp(0.75 + aPos.y * 0.03, 0.55, 1.15);
                    vColor = aColor * shade;
                }
            """.trimIndent()
            val fsSrc = """
                precision mediump float;
                varying vec3 vColor;
                void main() {
                    gl_FragColor = vec4(vColor, 1.0);
                }
            """.trimIndent()
            val vs = compileShader(GLES30.GL_VERTEX_SHADER, vsSrc)
            val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fsSrc)
            return GLES30.glCreateProgram().also { prog ->
                GLES30.glAttachShader(prog, vs)
                GLES30.glAttachShader(prog, fs)
                GLES30.glBindAttribLocation(prog, 0, "aPos")
                GLES30.glBindAttribLocation(prog, 1, "aColor")
                GLES30.glLinkProgram(prog)
                GLES30.glDeleteShader(vs)
                GLES30.glDeleteShader(fs)
            }
        }

        private fun compileShader(type: Int, src: String): Int =
            GLES30.glCreateShader(type).also { shader ->
                GLES30.glShaderSource(shader, src)
                GLES30.glCompileShader(shader)
            }
    }
}
