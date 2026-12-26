package com.lokara.studio

import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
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
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Manages the zero-copy Flutter Texture / SurfaceTexture native 3D viewport
 * using EGL14 + OpenGL ES 3.0 on a dedicated background thread (Phases 0.2, 6.1 & 6.2).
 *
 * Supports real vertex normals, directional key sun light, warm point light,
 * focused spot light, environment background moods, basic material presets,
 * live resize, pause/resume, surface recreation, and dirty-version uploads
 * (zero per-frame CPU mesh copies).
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
    @Volatile private var fovDeg: Float = 48f
    @Volatile private var targetX: Float = 0f
    @Volatile private var targetY: Float = 2.5f
    @Volatile private var targetZ: Float = 0f
    @Volatile private var showGrid: Boolean = true
    @Volatile private var showAxes: Boolean = true
    @Volatile private var showWireframe: Boolean = false
    @Volatile private var debugView: String = "shaded"
    @Volatile private var showGizmo: Boolean = true
    @Volatile private var gizmoX: Float = 0f
    @Volatile private var gizmoY: Float = 4.2f
    @Volatile private var gizmoZ: Float = 0f
    @Volatile private var paused: Boolean = false

    // Phase 6.2 Lighting, Environment & Material state
    @Volatile private var sunElevationDeg: Float = 32f
    @Volatile private var sunAzimuthDeg: Float = 42f
    @Volatile private var pointLightEnabled: Boolean = true
    @Volatile private var spotLightEnabled: Boolean = false
    @Volatile private var environmentMood: String = "golden_hour"
    @Volatile private var materialPreset: String = "terrain_pbr"
    // Phase 6.4 Visual Quality state
    @Volatile private var toneMappingMode: String = "aces_filmic"
    @Volatile private var fogEnabled: Boolean = true
    @Volatile private var fogDensity: Float = 0.20f
    @Volatile private var shadowsEnabled: Boolean = true
    // Phase 7.1 / 7.2 chunk boundary seam overlay
    @Volatile private var showChunkSeam: Boolean = false
    @Volatile private var isMultiTerritory: Boolean = false
    // Generate World theme rendering mode (0=PBR photoreal/realistic/cinematic, 1=scifi, 2=fantasy, 3=cartoon)
    @Volatile private var worldThemeMode: Float = 0f

    @Volatile private var gpuVendor: String = "Probing GPU..."
    @Volatile private var gpuRenderer: String = "Pending GL context"
    @Volatile private var gpuVersion: String = "OpenGL ES 3.0"
    @Volatile private var uploadedVertexCount: Int = 0
    @Volatile private var uploadedTriangleCount: Int = 0
    @Volatile private var lastFrameTimeMs: Double = 0.0
    @Volatile private var lastFps: Double = 0.0
    @Volatile private var uploadedMeshBytes: Int = 0
    @Volatile private var meshUploadCount: Int = 0

    // Cached arrays kept for seamless EGL surface recreation without re-sending from Dart
    private var lastPositions: FloatArray? = null
    private var lastNormals: FloatArray? = null
    private var lastColors: FloatArray? = null
    private var lastIndices: IntArray? = null
    private var hasPendingMesh: Boolean = false
    @Volatile private var pendingSnapshotPath: String? = null
    @Volatile private var pendingSnapshotResult: MethodChannel.Result? = null
    @Volatile private var pendingGlbLoadPath: String? = null
    @Volatile private var pendingGlbResult: MethodChannel.Result? = null
    @Volatile private var pendingGlbClear: Boolean = false
    @Volatile private var activeGlbPath: String? = null
    @Volatile private var activeSkyboxPhotoPath: String? = null
    @Volatile private var pendingSkyboxPhotoDirty: Boolean = false
    @Volatile private var activeRendererBackend: String = "gles30"
    @Volatile private var filamentLightingDirty: Boolean = true
    private val mainUiHandler = android.os.Handler(android.os.Looper.getMainLooper())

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
                val texId = createSurfaceInternal(width, height)
                result.success(texId)
            }
            "recreateSurface" -> {
                val width = (call.argument<Int>("width") ?: viewportWidth).coerceIn(64, 4096)
                val height = (call.argument<Int>("height") ?: viewportHeight).coerceIn(64, 4096)
                val texId = createSurfaceInternal(width, height)
                result.success(texId)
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
                val nrmArr = computeSmoothNormals(posArr, idxArr)
                stateLock.withLock {
                    lastPositions = posArr
                    lastNormals = nrmArr
                    lastColors = colArr
                    lastIndices = idxArr
                    hasPendingMesh = true
                    uploadedVertexCount = posArr.size / 3
                    uploadedTriangleCount = idxArr.size / 3
                    uploadedMeshBytes = (posArr.size + nrmArr.size + colArr.size + idxArr.size) * 4
                    meshUploadCount += 1
                }
                result.success(true)
            }
            "setCameraOrbit" -> {
                yawRad = call.argument<Double>("yaw") ?: yawRad
                pitchRad = (call.argument<Double>("pitch") ?: pitchRad).coerceIn(0.08, 1.45)
                distanceM = (call.argument<Double>("distance") ?: distanceM).coerceIn(6.0, 160.0)
                fovDeg = ((call.argument<Double>("fovDeg"))?.toFloat() ?: fovDeg).coerceIn(24f, 75f)
                targetX = (call.argument<Double>("targetX"))?.toFloat() ?: targetX
                targetY = (call.argument<Double>("targetY"))?.toFloat() ?: targetY
                targetZ = (call.argument<Double>("targetZ"))?.toFloat() ?: targetZ
                result.success(true)
            }
            "setShowGrid" -> {
                showGrid = call.argument<Boolean>("showGrid") ?: true
                result.success(true)
            }
            "setShowAxes" -> {
                showAxes = call.argument<Boolean>("showAxes") ?: true
                result.success(true)
            }
            "setDebugView" -> {
                val view = call.argument<String>("debugView") ?: "shaded"
                debugView = view
                showWireframe = view == "wireframe"
                result.success(true)
            }
            "setGizmoState" -> {
                showGizmo = call.argument<Boolean>("showGizmo") ?: true
                gizmoX = (call.argument<Double>("x"))?.toFloat() ?: gizmoX
                gizmoY = (call.argument<Double>("y"))?.toFloat() ?: gizmoY
                gizmoZ = (call.argument<Double>("z"))?.toFloat() ?: gizmoZ
                result.success(true)
            }
            "setWireframe" -> {
                showWireframe = call.argument<Boolean>("wireframe") ?: false
                result.success(true)
            }
            "setSceneLighting" -> {
                sunElevationDeg = ((call.argument<Double>("sunElevationDeg"))?.toFloat() ?: sunElevationDeg).coerceIn(8f, 85f)
                sunAzimuthDeg = (call.argument<Double>("sunAzimuthDeg"))?.toFloat() ?: sunAzimuthDeg
                pointLightEnabled = call.argument<Boolean>("pointLightEnabled") ?: pointLightEnabled
                spotLightEnabled = call.argument<Boolean>("spotLightEnabled") ?: spotLightEnabled
                environmentMood = call.argument<String>("environmentMood") ?: environmentMood
                materialPreset = call.argument<String>("materialPreset") ?: materialPreset
                filamentLightingDirty = true
                result.success(true)
            }
            "setVisualQuality" -> {
                toneMappingMode = call.argument<String>("toneMapping") ?: toneMappingMode
                fogEnabled = call.argument<Boolean>("fogEnabled") ?: fogEnabled
                fogDensity = ((call.argument<Double>("fogDensity"))?.toFloat() ?: fogDensity).coerceIn(0.05f, 0.55f)
                shadowsEnabled = call.argument<Boolean>("shadowsEnabled") ?: shadowsEnabled
                filamentLightingDirty = true
                result.success(true)
            }
            "applyWorldPbrBundle" -> {
                val theme = (call.argument<String>("theme") ?: "photorealistic").lowercase()
                worldThemeMode = when (theme) {
                    "scifi" -> 1f
                    "fantasy" -> 2f
                    "cartoon" -> 3f
                    else -> 0f // photorealistic, realistic, cinematic
                }
                environmentMood = call.argument<String>("environmentMood") ?: environmentMood
                sunElevationDeg = ((call.argument<Double>("sunElevationDeg"))?.toFloat() ?: sunElevationDeg).coerceIn(8f, 85f)
                fogDensity = ((call.argument<Double>("fogDensity"))?.toFloat() ?: fogDensity).coerceIn(0.05f, 0.55f)
                toneMappingMode = call.argument<String>("toneMapping") ?: toneMappingMode
                shadowsEnabled = call.argument<Boolean>("shadowsEnabled") ?: true
                fogEnabled = true
                filamentLightingDirty = true
                result.success(true)
            }
            "setShowChunkSeam" -> {
                showChunkSeam = call.argument<Boolean>("showChunkSeam") ?: false
                isMultiTerritory = call.argument<Boolean>("isMultiTerritory") ?: isMultiTerritory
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
                        "activeRenderer" to activeRendererBackend,
                        "activeGlbPath" to (activeGlbPath ?: ""),
                        "filamentInitError" to LokaraFilamentPbrEngine.initError,
                        "vulkanSupported" to vulkanLevel,
                        "surfaceAttached" to (surfaceEntry != null),
                        "filamentAvailable" to LokaraFilamentPbrEngine.ensureNativeInit(),
                        "vertexCount" to uploadedVertexCount,
                        "triangleCount" to uploadedTriangleCount,
                        "frameTimeMs" to lastFrameTimeMs,
                        "fps" to lastFps,
                        "meshBytes" to uploadedMeshBytes,
                        "meshUploadCount" to meshUploadCount
                    )
                )
            }
            "probeFilamentStatus" -> {
                val ok = LokaraFilamentPbrEngine.ensureNativeInit()
                result.success(
                    mapOf(
                        "filamentInitialized" to ok,
                        "filamentVersion" to "1.82.0",
                        "activeRenderer" to activeRendererBackend,
                        "activeGlbPath" to (activeGlbPath ?: ""),
                        "skyboxPhotoPath" to (activeSkyboxPhotoPath ?: ""),
                        "initError" to LokaraFilamentPbrEngine.initError
                    )
                )
            }
            "loadGlbAsset" -> {
                val glbPath = call.argument<String>("path") ?: ""
                val surface = renderSurface
                if (glbPath.isBlank() || !File(glbPath).exists()) {
                    result.error("GLB_NOT_FOUND", "glTF/GLB asset not found: $glbPath", null)
                } else if (surface == null || renderThread == null) {
                    result.error("NO_SURFACE", "Attach viewport surface before loading a GLB scene.", null)
                } else if (pendingGlbResult != null) {
                    result.error("BUSY", "Another GLB load is already in progress.", null)
                } else {
                    paused = false
                    pendingGlbClear = false
                    pendingGlbResult = result
                    pendingGlbLoadPath = glbPath
                }
            }
            "clearGlbAsset" -> {
                pendingGlbLoadPath = null
                activeGlbPath = null
                pendingGlbClear = true
                result.success(true)
            }
            "setSkyboxPhoto" -> {
                val path = call.argument<String>("path")?.trim()
                if (!path.isNullOrEmpty() && !File(path).exists()) {
                    result.error("SKY_NOT_FOUND", "Sky photo not found: $path", null)
                } else {
                    activeSkyboxPhotoPath = path?.takeIf { it.isNotEmpty() }
                    pendingSkyboxPhotoDirty = true
                    filamentLightingDirty = true
                    result.success(true)
                }
            }
            "pauseSurface" -> {
                paused = true
                result.success(true)
            }
            "resumeSurface" -> {
                paused = false
                result.success(true)
            }
            "captureSnapshot" -> {
                val outPath = call.argument<String>("outputPath")
                if (outPath.isNullOrBlank() || renderThread == null || paused) {
                    result.success(false)
                    return
                }
                if (pendingSnapshotResult != null) {
                    result.success(false)
                    return
                }
                pendingSnapshotPath = outPath
                pendingSnapshotResult = result
            }
            "captureGlbVista" -> {
                val glbPath = call.argument<String>("glbPath") ?: ""
                val outPath = call.argument<String>("outputPath") ?: ""
                val envMood = call.argument<String>("environmentMood") ?: environmentMood
                val sunEl = (call.argument<Number>("sunElevationDeg")?.toFloat()) ?: sunElevationDeg
                val fogDens = (call.argument<Number>("fogDensity")?.toFloat()) ?: fogDensity
                val tm = call.argument<String>("toneMapping") ?: toneMappingMode
                val skyPath = call.argument<String>("skyboxPhotoPath")?.takeIf { it.isNotBlank() }
                    ?: activeSkyboxPhotoPath
                if (glbPath.isBlank() || !File(glbPath).exists()) {
                    result.success(mapOf("ok" to false, "error" to "GLB file not found: $glbPath"))
                    return
                }
                if (outPath.isBlank()) {
                    result.success(mapOf("ok" to false, "error" to "outputPath is required"))
                    return
                }
                captureGlbVistaOffscreen(
                    glbPath = glbPath,
                    outputPath = outPath,
                    environmentMood = envMood,
                    sunElevationDeg = sunEl,
                    fogDensity = fogDens,
                    toneMapping = tm,
                    skyboxPhotoPath = skyPath,
                    result = result
                )
            }
            "disposeSurface" -> {
                val reqTexId = call.argument<Number>("textureId")?.toLong()
                val curTexId = surfaceEntry?.id()
                if (reqTexId == null || reqTexId == curTexId) {
                    disposeSurfaceInternal()
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun createSurfaceInternal(width: Int, height: Int): Long {
        disposeSurfaceInternal()
        viewportWidth = width
        viewportHeight = height
        val entry = textureRegistry.createSurfaceTexture()
        entry.surfaceTexture().setDefaultBufferSize(width, height)
        val surface = Surface(entry.surfaceTexture())
        surfaceEntry = entry
        renderSurface = surface
        paused = false
        stateLock.withLock {
            if (lastPositions != null && lastIndices != null) {
                hasPendingMesh = true
            }
        }
        renderThread = GlViewportThread(surface).apply { start() }
        return entry.id()
    }

    private val offscreenSnapshotBusy = java.util.concurrent.atomic.AtomicBoolean(false)

    private fun captureGlbVistaOffscreen(
        glbPath: String,
        outputPath: String,
        environmentMood: String,
        sunElevationDeg: Float,
        fogDensity: Float,
        toneMapping: String,
        skyboxPhotoPath: String?,
        result: MethodChannel.Result
    ) {
        if (!offscreenSnapshotBusy.compareAndSet(false, true)) {
            result.success(mapOf("ok" to false, "error" to "Another offscreen snapshot is already running"))
            return
        }
        val w = 960
        val h = 540
        val entry = try {
            textureRegistry.createSurfaceTexture().also {
                it.surfaceTexture().setDefaultBufferSize(w, h)
            }
        } catch (t: Throwable) {
            offscreenSnapshotBusy.set(false)
            result.success(mapOf("ok" to false, "error" to "createSurfaceTexture failed: ${t.message}"))
            return
        }
        val offSurface = Surface(entry.surfaceTexture())
        Thread({
            var offEngine: LokaraFilamentPbrEngine? = null
            var saved = false
            var errMsg: String? = null
            try {
                offEngine = LokaraFilamentPbrEngine()
                if (!offEngine.attachSurface(offSurface, w, h)) {
                    errMsg = LokaraFilamentPbrEngine.initError ?: "Offscreen attachSurface failed"
                } else {
                    if (!skyboxPhotoPath.isNullOrBlank() && File(skyboxPhotoPath).exists()) {
                        offEngine.setSkyboxPhotoPath(skyboxPhotoPath)
                    }
                    offEngine.applyLightingAndFog(
                        environmentMood = environmentMood,
                        sunElevationDeg = sunElevationDeg,
                        sunAzimuthDeg = sunAzimuthDeg,
                        fogEnabled = true,
                        fogDensity = fogDensity,
                        toneMapping = toneMapping,
                        shadowsEnabled = true
                    )
                    if (!offEngine.loadGlbFromPath(glbPath)) {
                        errMsg = LokaraFilamentPbrEngine.initError ?: "Offscreen GLB load failed"
                    } else {
                        val frame = offEngine.recommendedCameraFrame()
                        val tx = (frame?.get("targetX") ?: 0.0).toFloat()
                        val ty = (frame?.get("targetY") ?: 3.2).toFloat()
                        val tz = (frame?.get("targetZ") ?: 0.0).toFloat()
                        val dist = (frame?.get("distance") ?: 62.0).toFloat()
                        val yaw = frame?.get("yaw") ?: 0.52
                        val pitch = frame?.get("pitch") ?: 0.22
                        val cy = (ty + dist * sin(pitch).toFloat()).coerceAtLeast(1.8f)
                        val horiz = dist * cos(pitch).toFloat()
                        val cx = tx + horiz * sin(yaw).toFloat()
                        val cz = tz + horiz * cos(yaw).toFloat()

                        for (warm in 0 until 3) {
                            offEngine.renderFrame(cx, cy, cz, tx, ty, tz)
                            Thread.sleep(24)
                        }
                        saved = offEngine.captureSnapshotPng(cx, cy, cz, tx, ty, tz, outputPath)
                        if (!saved) {
                            errMsg = LokaraFilamentPbrEngine.initError ?: "captureSnapshotPng returned false"
                        }
                    }
                }
            } catch (t: Throwable) {
                errMsg = t.message ?: t.javaClass.simpleName
            } finally {
                try {
                    offEngine?.destroy()
                } catch (_: Throwable) {}
                try {
                    offSurface.release()
                } catch (_: Throwable) {}
                offscreenSnapshotBusy.set(false)
                mainUiHandler.post {
                    try {
                        entry.release()
                    } catch (_: Throwable) {}
                    result.success(
                        mapOf(
                            "ok" to saved,
                            "path" to outputPath,
                            "error" to errMsg
                        )
                    )
                }
            }
        }, "LokaraVistaSnapshot").start()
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
        val danglingGlb = pendingGlbResult
        pendingGlbResult = null
        pendingGlbLoadPath = null
        if (danglingGlb != null) {
            mainUiHandler.post { danglingGlb.success(mapOf("ok" to false, "error" to "Surface disposed")) }
        }
        val danglingSnap = pendingSnapshotResult
        pendingSnapshotResult = null
        pendingSnapshotPath = null
        if (danglingSnap != null) {
            mainUiHandler.post { danglingSnap.success(false) }
        }
        renderThread?.requestStop()
        renderThread = null
        activeRendererBackend = "gles30"
        renderSurface?.release()
        renderSurface = null
        surfaceEntry?.release()
        surfaceEntry = null
    }

    private fun computeSmoothNormals(pos: FloatArray, idx: IntArray): FloatArray {
        val normals = FloatArray(pos.size)
        val triCount = idx.size / 3
        for (t in 0 until triCount) {
            val i0 = idx[t * 3] * 3
            val i1 = idx[t * 3 + 1] * 3
            val i2 = idx[t * 3 + 2] * 3
            if (i0 + 2 >= pos.size || i1 + 2 >= pos.size || i2 + 2 >= pos.size) continue
            val e1x = pos[i1] - pos[i0]
            val e1y = pos[i1 + 1] - pos[i0 + 1]
            val e1z = pos[i1 + 2] - pos[i0 + 2]
            val e2x = pos[i2] - pos[i0]
            val e2y = pos[i2 + 1] - pos[i0 + 1]
            val e2z = pos[i2 + 2] - pos[i0 + 2]
            val nx = e1y * e2z - e1z * e2y
            val ny = e1z * e2x - e1x * e2z
            val nz = e1x * e2y - e1y * e2x
            normals[i0] += nx; normals[i0 + 1] += ny; normals[i0 + 2] += nz
            normals[i1] += nx; normals[i1 + 1] += ny; normals[i1 + 2] += nz
            normals[i2] += nx; normals[i2 + 1] += ny; normals[i2 + 2] += nz
        }
        val vCount = pos.size / 3
        for (v in 0 until vCount) {
            val o = v * 3
            val len = sqrt(normals[o] * normals[o] + normals[o + 1] * normals[o + 1] + normals[o + 2] * normals[o + 2])
            if (len > 1e-6f) {
                normals[o] /= len; normals[o + 1] /= len; normals[o + 2] /= len
            } else {
                normals[o] = 0f; normals[o + 1] = 1f; normals[o + 2] = 0f
            }
        }
        return normals
    }

    private inner class GlViewportThread(private val outputSurface: Surface) : Thread("LokaraGlViewport") {
        private val running = AtomicBoolean(true)

        fun requestStop() {
            running.set(false)
            try {
                join(1200)
            } catch (_: InterruptedException) {
            }
        }

        private inner class GlesContextHolder(
            val display: EGLDisplay,
            val context: EGLContext,
            val surface: EGLSurface
        )

        private fun createGlesContext(): GlesContextHolder? {
            val eglDisplay: EGLDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            if (eglDisplay == EGL14.EGL_NO_DISPLAY) return null
            val version = IntArray(2)
            if (!EGL14.eglInitialize(eglDisplay, version, 0, version, 1)) return null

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
                return null
            }
            val eglConfig = configs[0] ?: return null

            val ctxAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE)
            var eglContext: EGLContext = EGL14.eglCreateContext(eglDisplay, eglConfig, EGL14.EGL_NO_CONTEXT, ctxAttribs, 0)
            if (eglContext == EGL14.EGL_NO_CONTEXT) {
                val fallbackAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
                eglContext = EGL14.eglCreateContext(eglDisplay, eglConfig, EGL14.EGL_NO_CONTEXT, fallbackAttribs, 0)
            }
            if (eglContext == EGL14.EGL_NO_CONTEXT) {
                EGL14.eglTerminate(eglDisplay)
                return null
            }

            val surfAttribs = intArrayOf(EGL14.EGL_NONE)
            val eglSurface: EGLSurface = EGL14.eglCreateWindowSurface(eglDisplay, eglConfig, outputSurface, surfAttribs, 0)
            if (eglSurface == EGL14.EGL_NO_SURFACE) {
                EGL14.eglDestroyContext(eglDisplay, eglContext)
                EGL14.eglTerminate(eglDisplay)
                return null
            }

            if (!EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) {
                EGL14.eglDestroySurface(eglDisplay, eglSurface)
                EGL14.eglDestroyContext(eglDisplay, eglContext)
                EGL14.eglTerminate(eglDisplay)
                return null
            }

            gpuVendor = GLES30.glGetString(GLES30.GL_VENDOR) ?: "Unknown Vendor"
            gpuRenderer = GLES30.glGetString(GLES30.GL_RENDERER) ?: "Unknown GPU"
            gpuVersion = GLES30.glGetString(GLES30.GL_VERSION) ?: "GLES 3.0"
            return GlesContextHolder(eglDisplay, eglContext, eglSurface)
        }

        private fun destroyGlesContext(holder: GlesContextHolder, prog: Int) {
            if (prog != 0) {
                try { GLES30.glDeleteProgram(prog) } catch (_: Throwable) {}
            }
            try {
                EGL14.eglMakeCurrent(holder.display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                EGL14.eglDestroySurface(holder.display, holder.surface)
                EGL14.eglDestroyContext(holder.display, holder.context)
                EGL14.eglTerminate(holder.display)
            } catch (_: Throwable) {}
        }

        override fun run() {
            val initialGles = createGlesContext() ?: return
            var gles: GlesContextHolder? = initialGles
            var eglDisplay: EGLDisplay = initialGles.display
            var eglContext: EGLContext = initialGles.context
            var eglSurface: EGLSurface = initialGles.surface
            var filamentEngine: LokaraFilamentPbrEngine? = null
            var filamentMode = false
            activeRendererBackend = "gles30"

            var program = buildProgram()
            var uMvpLoc = GLES30.glGetUniformLocation(program, "uMvp")
            var uCamPosLoc = GLES30.glGetUniformLocation(program, "uCamPos")
            var uSunDirLoc = GLES30.glGetUniformLocation(program, "uSunDir")
            var uSunColorLoc = GLES30.glGetUniformLocation(program, "uSunColor")
            var uAmbientLoc = GLES30.glGetUniformLocation(program, "uAmbient")
            var uPointEnabledLoc = GLES30.glGetUniformLocation(program, "uPointEnabled")
            var uSpotEnabledLoc = GLES30.glGetUniformLocation(program, "uSpotEnabled")
            var uMaterialModeLoc = GLES30.glGetUniformLocation(program, "uMaterialMode")
            var uUnlitLoc = GLES30.glGetUniformLocation(program, "uUnlit")
            var uNormalDebugLoc = GLES30.glGetUniformLocation(program, "uNormalDebug")
            var uFogColorLoc = GLES30.glGetUniformLocation(program, "uFogColor")
            var uFogEnabledLoc = GLES30.glGetUniformLocation(program, "uFogEnabled")
            var uFogDensityLoc = GLES30.glGetUniformLocation(program, "uFogDensity")
            var uToneMapLoc = GLES30.glGetUniformLocation(program, "uToneMap")
            var uShadowsEnabledLoc = GLES30.glGetUniformLocation(program, "uShadowsEnabled")
            var uThemeModeLoc = GLES30.glGetUniformLocation(program, "uThemeMode")

            fun rebindGlesLocations() {
                program = buildProgram()
                uMvpLoc = GLES30.glGetUniformLocation(program, "uMvp")
                uCamPosLoc = GLES30.glGetUniformLocation(program, "uCamPos")
                uSunDirLoc = GLES30.glGetUniformLocation(program, "uSunDir")
                uSunColorLoc = GLES30.glGetUniformLocation(program, "uSunColor")
                uAmbientLoc = GLES30.glGetUniformLocation(program, "uAmbient")
                uPointEnabledLoc = GLES30.glGetUniformLocation(program, "uPointEnabled")
                uSpotEnabledLoc = GLES30.glGetUniformLocation(program, "uSpotEnabled")
                uMaterialModeLoc = GLES30.glGetUniformLocation(program, "uMaterialMode")
                uUnlitLoc = GLES30.glGetUniformLocation(program, "uUnlit")
                uNormalDebugLoc = GLES30.glGetUniformLocation(program, "uNormalDebug")
                uFogColorLoc = GLES30.glGetUniformLocation(program, "uFogColor")
                uFogEnabledLoc = GLES30.glGetUniformLocation(program, "uFogEnabled")
                uFogDensityLoc = GLES30.glGetUniformLocation(program, "uFogDensity")
                uToneMapLoc = GLES30.glGetUniformLocation(program, "uToneMap")
                uShadowsEnabledLoc = GLES30.glGetUniformLocation(program, "uShadowsEnabled")
                uThemeModeLoc = GLES30.glGetUniformLocation(program, "uThemeMode")
                GLES30.glEnable(GLES30.GL_DEPTH_TEST)
            }

            // Default fallback mountain pyramid so viewport paints immediately on frame 1
            val defaultPos = floatArrayOf(
                -8f, 0f, -8f,   8f, 0f, -8f,   8f, 0f, 8f,   -8f, 0f, 8f,
                0f, 5.5f, 0f
            )
            val defaultIdx = intArrayOf(
                0, 1, 4,  1, 2, 4,  2, 3, 4,  3, 0, 4,
                0, 2, 1,  0, 3, 2
            )
            var meshPos = toFloatBuffer(defaultPos)
            var meshNrm = toFloatBuffer(computeSmoothNormals(defaultPos, defaultIdx))
            var meshCol = toFloatBuffer(
                floatArrayOf(
                    0.18f, 0.56f, 0.36f,  0.18f, 0.56f, 0.36f,  0.16f, 0.64f, 0.88f,  0.16f, 0.64f, 0.88f,
                    0.96f, 0.74f, 0.22f
                )
            )
            var meshIdx = toIntBuffer(defaultIdx)
            var indexCount = defaultIdx.size
            var wireIdx = buildWireIndices(defaultIdx)
            var wireIndexCount = wireIdx.capacity()

            val gridVerts = buildGridLines()
            val gridPos = toFloatBuffer(gridVerts.first)
            val gridCol = toFloatBuffer(gridVerts.second)
            val gridNrm = toFloatBuffer(FloatArray(gridVerts.first.size) { i -> if (i % 3 == 1) 1f else 0f })
            val gridVertCount = gridVerts.first.size / 3

            val axesPos = toFloatBuffer(
                floatArrayOf(
                    0f, 0f, 0f,  8f, 0f, 0f,
                    0f, 0f, 0f,  0f, 8f, 0f,
                    0f, 0f, 0f,  0f, 0f, -8f
                )
            )
            val axesCol = toFloatBuffer(
                floatArrayOf(
                    0.95f, 0.30f, 0.30f,  0.95f, 0.30f, 0.30f,
                    0.30f, 0.90f, 0.45f,  0.30f, 0.90f, 0.45f,
                    0.30f, 0.62f, 0.98f,  0.30f, 0.62f, 0.98f
                )
            )
            val axesNrm = toFloatBuffer(FloatArray(18) { i -> if (i % 3 == 1) 1f else 0f })

            val projMatrix = FloatArray(16)
            val viewMatrix = FloatArray(16)
            val mvpMatrix = FloatArray(16)

            GLES30.glEnable(GLES30.GL_DEPTH_TEST)

            while (running.get()) {
                if (paused) {
                    try {
                        sleep(50)
                    } catch (_: InterruptedException) {
                    }
                    continue
                }

                // Handle clearGlbAsset request: switch back to GLES30 cleanly.
                if (pendingGlbClear) {
                    pendingGlbClear = false
                    if (filamentMode) {
                        filamentEngine?.destroy()
                        filamentEngine = null
                        filamentMode = false
                        activeRendererBackend = "gles30"
                        val restored = createGlesContext()
                        if (restored != null) {
                            gles = restored
                            eglDisplay = restored.display
                            eglContext = restored.context
                            eglSurface = restored.surface
                            rebindGlesLocations()
                        } else {
                            break
                        }
                    }
                }

                // Handle loadGlbAsset request on this dedicated render thread.
                val reqGlb = pendingGlbLoadPath
                val reqGlbCb = pendingGlbResult
                if (reqGlb != null && reqGlbCb != null) {
                    pendingGlbLoadPath = null
                    pendingGlbResult = null
                    // Release GLES30 EGLSurface BEFORE Filament creates its own SwapChain on outputSurface.
                    if (gles != null) {
                        destroyGlesContext(gles!!, program)
                        gles = null
                        program = 0
                    }
                    val fEngine = filamentEngine ?: LokaraFilamentPbrEngine()
                    val attached = if (fEngine.isReady && fEngine.hasGlbAsset) {
                        true
                    } else {
                        fEngine.attachSurface(outputSurface, viewportWidth, viewportHeight)
                    }
                    if (attached) {
                        val customSky = activeSkyboxPhotoPath
                        if (!customSky.isNullOrBlank()) {
                            pendingSkyboxPhotoDirty = false
                            fEngine.setSkyboxPhotoPath(customSky)
                        }
                        fEngine.applyLightingAndFog(
                            environmentMood = environmentMood,
                            sunElevationDeg = sunElevationDeg,
                            sunAzimuthDeg = sunAzimuthDeg,
                            fogEnabled = fogEnabled,
                            fogDensity = fogDensity,
                            toneMapping = toneMappingMode,
                            shadowsEnabled = shadowsEnabled
                        )
                        val loaded = fEngine.loadGlbFromPath(reqGlb)
                        if (loaded) {
                            filamentEngine = fEngine
                            filamentMode = true
                            filamentLightingDirty = false
                            activeGlbPath = reqGlb
                            activeRendererBackend = "filament_1.82.0"
                            val frame = fEngine.recommendedCameraFrame()
                            if (frame != null) {
                                targetX = (frame["targetX"] ?: 0.0).toFloat()
                                targetY = (frame["targetY"] ?: 2.5).toFloat()
                                targetZ = (frame["targetZ"] ?: 0.0).toFloat()
                                distanceM = (frame["distance"] ?: distanceM).coerceIn(1.5, 320.0)
                                yawRad = frame["yaw"] ?: yawRad
                                pitchRad = (frame["pitch"] ?: pitchRad).coerceIn(0.10, 1.42)
                            }
                            mainUiHandler.post {
                                reqGlbCb.success(
                                    mapOf(
                                        "ok" to true,
                                        "path" to reqGlb,
                                        "activeRenderer" to "filament_1.82.0",
                                        "filamentVersion" to "1.82.0",
                                        "skyboxPhotoPath" to (fEngine.activeSkyboxPhotoPath ?: ""),
                                        "recommendedOrbit" to frame
                                    )
                                )
                            }
                        } else {
                            fEngine.destroy()
                            filamentEngine = null
                            filamentMode = false
                            activeGlbPath = null
                            activeRendererBackend = "gles30"
                            val err = LokaraFilamentPbrEngine.initError ?: "Failed to parse GLB asset"
                            val restored = createGlesContext()
                            if (restored != null) {
                                gles = restored
                                eglDisplay = restored.display
                                eglContext = restored.context
                                eglSurface = restored.surface
                                rebindGlesLocations()
                            }
                            mainUiHandler.post {
                                reqGlbCb.success(mapOf("ok" to false, "error" to err))
                            }
                        }
                    } else {
                        fEngine.destroy()
                        filamentEngine = null
                        filamentMode = false
                        activeGlbPath = null
                        activeRendererBackend = "gles30"
                        val err = LokaraFilamentPbrEngine.initError ?: "Filament engine attachSurface failed"
                        val restored = createGlesContext()
                        if (restored != null) {
                            gles = restored
                            eglDisplay = restored.display
                            eglContext = restored.context
                            eglSurface = restored.surface
                            rebindGlesLocations()
                        }
                        mainUiHandler.post {
                            reqGlbCb.success(mapOf("ok" to false, "error" to err))
                        }
                    }
                }

                // Active Google Filament 1.82.0 PBR rendering branch.
                if (filamentMode && filamentEngine != null) {
                    val fEngine = filamentEngine!!
                    val frameStartNs = System.nanoTime()
                    fEngine.resizeIfChanged(viewportWidth, viewportHeight, fovDeg.toDouble())
                    if (pendingSkyboxPhotoDirty) {
                        pendingSkyboxPhotoDirty = false
                        fEngine.setSkyboxPhotoPath(activeSkyboxPhotoPath)
                        filamentLightingDirty = true
                    }
                    if (filamentLightingDirty) {
                        filamentLightingDirty = false
                        fEngine.applyLightingAndFog(
                            environmentMood = environmentMood,
                            sunElevationDeg = sunElevationDeg,
                            sunAzimuthDeg = sunAzimuthDeg,
                            fogEnabled = fogEnabled,
                            fogDensity = fogDensity,
                            toneMapping = toneMappingMode,
                            shadowsEnabled = shadowsEnabled
                        )
                    }
                    val camDist = distanceM.toFloat()
                    val cy = (targetY + camDist * sin(pitchRad).toFloat()).coerceAtLeast(1.8f)
                    val horiz = camDist * cos(pitchRad).toFloat()
                    val cx = targetX + horiz * sin(yawRad).toFloat()
                    val cz = targetZ + horiz * cos(yawRad).toFloat()

                    val snapPath = pendingSnapshotPath
                    val snapCallback = pendingSnapshotResult
                    if (snapPath != null && snapCallback != null) {
                        pendingSnapshotPath = null
                        pendingSnapshotResult = null
                        val saved = fEngine.captureSnapshotPng(cx, cy, cz, targetX, targetY, targetZ, snapPath)
                        mainUiHandler.post { snapCallback.success(saved) }
                    } else {
                        fEngine.renderFrame(cx, cy, cz, targetX, targetY, targetZ)
                    }
                    val renderMs = (System.nanoTime() - frameStartNs) / 1_000_000.0
                    lastFrameTimeMs = if (lastFrameTimeMs == 0.0) renderMs else (lastFrameTimeMs * 0.8 + renderMs * 0.2)
                    lastFps = if (lastFrameTimeMs > 0.05) (1000.0 / lastFrameTimeMs.coerceAtLeast(16.0)) else 60.0
                    try {
                        sleep(16)
                    } catch (_: InterruptedException) {
                    }
                    continue
                }

                if (gles == null) {
                    break
                }

                // Consume updated Rust procedural mesh only when dirty (zero per-frame CPU copies)
                var newPos: FloatArray? = null
                var newNrm: FloatArray? = null
                var newCol: FloatArray? = null
                var newIdx: IntArray? = null
                if (hasPendingMesh) {
                    stateLock.withLock {
                        if (hasPendingMesh) {
                            newPos = lastPositions
                            newNrm = lastNormals
                            newCol = lastColors
                            newIdx = lastIndices
                            hasPendingMesh = false
                        }
                    }
                }
                if (newPos != null && newNrm != null && newCol != null && newIdx != null) {
                    meshPos = toFloatBuffer(newPos!!)
                    meshNrm = toFloatBuffer(newNrm!!)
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

                // Environment background mood & sun/ambient palette
                when (environmentMood) {
                    "daylight" -> {
                        GLES30.glClearColor(0.16f, 0.28f, 0.44f, 1.0f)
                        GLES30.glUseProgram(program)
                        GLES30.glUniform3f(uSunColorLoc, 1.0f, 0.98f, 0.92f)
                        GLES30.glUniform3f(uAmbientLoc, 0.28f, 0.34f, 0.42f)
                        GLES30.glUniform3f(uFogColorLoc, 0.16f, 0.28f, 0.44f)
                    }
                    "dusk" -> {
                        GLES30.glClearColor(0.08f, 0.06f, 0.16f, 1.0f)
                        GLES30.glUseProgram(program)
                        GLES30.glUniform3f(uSunColorLoc, 0.92f, 0.46f, 0.52f)
                        GLES30.glUniform3f(uAmbientLoc, 0.16f, 0.14f, 0.28f)
                        GLES30.glUniform3f(uFogColorLoc, 0.08f, 0.06f, 0.16f)
                    }
                    "alpine_mist" -> {
                        GLES30.glClearColor(0.18f, 0.24f, 0.29f, 1.0f)
                        GLES30.glUseProgram(program)
                        GLES30.glUniform3f(uSunColorLoc, 0.86f, 0.92f, 0.96f)
                        GLES30.glUniform3f(uAmbientLoc, 0.34f, 0.38f, 0.42f)
                        GLES30.glUniform3f(uFogColorLoc, 0.18f, 0.24f, 0.29f)
                    }
                    else -> { // golden_hour
                        GLES30.glClearColor(0.07f, 0.09f, 0.16f, 1.0f)
                        GLES30.glUseProgram(program)
                        GLES30.glUniform3f(uSunColorLoc, 1.0f, 0.84f, 0.58f)
                        GLES30.glUniform3f(uAmbientLoc, 0.18f, 0.22f, 0.30f)
                        GLES30.glUniform3f(uFogColorLoc, 0.07f, 0.09f, 0.16f)
                    }
                }
                GLES30.glUniform1f(uFogEnabledLoc, if (fogEnabled) 1f else 0f)
                GLES30.glUniform1f(uFogDensityLoc, fogDensity)
                GLES30.glUniform1f(uShadowsEnabledLoc, if (shadowsEnabled) 1f else 0f)
                val tmMode = when (toneMappingMode) {
                    "reinhard" -> 1f
                    "linear" -> 2f
                    else -> 0f // aces_filmic
                }
                GLES30.glUniform1f(uToneMapLoc, tmMode)
                GLES30.glUniform1f(uThemeModeLoc, worldThemeMode)
                GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)

                val aspect = w.toFloat() / h.toFloat()
                Matrix.perspectiveM(projMatrix, 0, fovDeg, aspect, 0.25f, 300f)

                val camDist = distanceM.toFloat()
                val cy = (targetY + camDist * sin(pitchRad).toFloat()).coerceAtLeast(1.5f)
                val horiz = camDist * cos(pitchRad).toFloat()
                val cx = targetX + horiz * sin(yawRad).toFloat()
                val cz = targetZ + horiz * cos(yawRad).toFloat()

                Matrix.setLookAtM(viewMatrix, 0, cx, cy, cz, targetX, targetY, targetZ, 0f, 1f, 0f)
                Matrix.multiplyMM(mvpMatrix, 0, projMatrix, 0, viewMatrix, 0)

                val elRad = Math.toRadians(sunElevationDeg.toDouble())
                val azRad = Math.toRadians(sunAzimuthDeg.toDouble())
                val sx = (cos(elRad) * sin(azRad)).toFloat()
                val sy = sin(elRad).toFloat()
                val sz = (cos(elRad) * cos(azRad)).toFloat()

                GLES30.glUniformMatrix4fv(uMvpLoc, 1, false, mvpMatrix, 0)
                GLES30.glUniform3f(uCamPosLoc, cx, cy, cz)
                GLES30.glUniform3f(uSunDirLoc, sx, sy, sz)
                GLES30.glUniform1f(uPointEnabledLoc, if (pointLightEnabled) 1f else 0f)
                GLES30.glUniform1f(uSpotEnabledLoc, if (spotLightEnabled) 1f else 0f)
                val matMode = when (materialPreset) {
                    "clay_matte" -> 1f
                    "metallic" -> 2f
                    else -> 0f
                }
                GLES30.glUniform1f(uMaterialModeLoc, matMode)
                GLES30.glUniform1f(uUnlitLoc, 0f)
                GLES30.glUniform1f(uNormalDebugLoc, if (debugView == "normals") 1f else 0f)

                // Draw world mesh
                meshPos.position(0)
                meshNrm.position(0)
                meshCol.position(0)
                GLES30.glEnableVertexAttribArray(0)
                GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 0, meshPos)
                GLES30.glEnableVertexAttribArray(1)
                GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, 0, meshCol)
                GLES30.glEnableVertexAttribArray(2)
                GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, 0, meshNrm)

                if (showWireframe && wireIndexCount > 0) {
                    GLES30.glUniform1f(uUnlitLoc, 1f)
                    wireIdx.position(0)
                    GLES30.glDrawElements(GLES30.GL_LINES, wireIndexCount, GLES30.GL_UNSIGNED_INT, wireIdx)
                } else {
                    meshIdx.position(0)
                    GLES30.glDrawElements(GLES30.GL_TRIANGLES, indexCount, GLES30.GL_UNSIGNED_INT, meshIdx)
                }

                // Draw floor grid
                if (showGrid && gridVertCount > 0) {
                    GLES30.glUniform1f(uUnlitLoc, 1f)
                    GLES30.glUniform1f(uNormalDebugLoc, 0f)
                    gridPos.position(0)
                    gridCol.position(0)
                    gridNrm.position(0)
                    GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 0, gridPos)
                    GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, 0, gridCol)
                    GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, 0, gridNrm)
                    GLES30.glDrawArrays(GLES30.GL_LINES, 0, gridVertCount)
                }

                // Draw world origin XYZ axes
                if (showAxes) {
                    GLES30.glUniform1f(uUnlitLoc, 1f)
                    GLES30.glUniform1f(uNormalDebugLoc, 0f)
                    axesPos.position(0)
                    axesCol.position(0)
                    axesNrm.position(0)
                    GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 0, axesPos)
                    GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, 0, axesCol)
                    GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, 0, axesNrm)
                    GLES30.glDrawArrays(GLES30.GL_LINES, 0, 6)
                }

                // Draw selected-object transform gizmo
                if (showGizmo) {
                    val gLen = 3.2f
                    val gx = gizmoX; val gy = gizmoY; val gz = gizmoZ
                    val gPos = toFloatBuffer(
                        floatArrayOf(
                            gx, gy, gz,  gx + gLen, gy, gz,
                            gx, gy, gz,  gx, gy + gLen, gz,
                            gx, gy, gz,  gx, gy, gz + gLen
                        )
                    )
                    GLES30.glUniform1f(uUnlitLoc, 1f)
                    GLES30.glUniform1f(uNormalDebugLoc, 0f)
                    GLES30.glDisable(GLES30.GL_DEPTH_TEST)
                    gPos.position(0)
                    axesCol.position(0)
                    axesNrm.position(0)
                    GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 0, gPos)
                    GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, 0, axesCol)
                    GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, 0, axesNrm)
                    GLES30.glDrawArrays(GLES30.GL_LINES, 0, 6)
                    GLES30.glEnable(GLES30.GL_DEPTH_TEST)
                }

                // Phase 7.1 glowing chunk seam boundary (east +X & south +Z shared edges)
                if (showChunkSeam) {
                    val posSnap = stateLock.withLock { lastPositions }
                    val vCount = (posSnap?.size ?: 0) / 3
                    val side = kotlin.math.sqrt(vCount.toDouble()).toInt()
                    if (side >= 4 && side * side == vCount && posSnap != null && posSnap.size >= vCount * 3) {
                        val segs = (side - 1) * 2
                        val sPos = FloatArray(segs * 6)
                        val sCol = FloatArray(segs * 6)
                        var p = 0
                        val seamIdx = if (isMultiTerritory) side / 2 else side - 1
                        for (iz in 0 until side - 1) {
                            val a = (iz * side + seamIdx) * 3
                            val b = ((iz + 1) * side + seamIdx) * 3
                            sPos[p] = posSnap[a]; sPos[p + 1] = posSnap[a + 1] + 0.18f; sPos[p + 2] = posSnap[a + 2]
                            sPos[p + 3] = posSnap[b]; sPos[p + 4] = posSnap[b + 1] + 0.18f; sPos[p + 5] = posSnap[b + 2]
                            sCol[p] = 0.25f; sCol[p + 1] = 0.92f; sCol[p + 2] = 1.0f
                            sCol[p + 3] = 0.25f; sCol[p + 4] = 0.92f; sCol[p + 5] = 1.0f
                            p += 6
                        }
                        for (ix in 0 until side - 1) {
                            val a = (seamIdx * side + ix) * 3
                            val b = (seamIdx * side + ix + 1) * 3
                            sPos[p] = posSnap[a]; sPos[p + 1] = posSnap[a + 1] + 0.18f; sPos[p + 2] = posSnap[a + 2]
                            sPos[p + 3] = posSnap[b]; sPos[p + 4] = posSnap[b + 1] + 0.18f; sPos[p + 5] = posSnap[b + 2]
                            sCol[p] = 0.25f; sCol[p + 1] = 0.92f; sCol[p + 2] = 1.0f
                            sCol[p + 3] = 0.25f; sCol[p + 4] = 0.92f; sCol[p + 5] = 1.0f
                            p += 6
                        }
                        val sPosBuf = toFloatBuffer(sPos)
                        val sColBuf = toFloatBuffer(sCol)
                        GLES30.glUniform1f(uUnlitLoc, 1f)
                        GLES30.glUniform1f(uNormalDebugLoc, 0f)
                        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 0, sPosBuf)
                        GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, 0, sColBuf)
                        GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, 0, sPosBuf)
                        GLES30.glDrawArrays(GLES30.GL_LINES, 0, segs * 2)
                    }
                }

                GLES30.glDisableVertexAttribArray(0)
                GLES30.glDisableVertexAttribArray(1)
                GLES30.glDisableVertexAttribArray(2)

                val snapPath = pendingSnapshotPath
                val snapCallback = pendingSnapshotResult
                if (snapPath != null && snapCallback != null) {
                    pendingSnapshotPath = null
                    pendingSnapshotResult = null
                    val saved = saveGlSnapshotPng(viewportWidth, viewportHeight, snapPath)
                    mainUiHandler.post { snapCallback.success(saved) }
                }

                EGL14.eglSwapBuffers(eglDisplay, eglSurface)
                val renderMs = (System.nanoTime() - frameStartNs) / 1_000_000.0
                lastFrameTimeMs = if (lastFrameTimeMs == 0.0) renderMs else (lastFrameTimeMs * 0.8 + renderMs * 0.2)
                lastFps = if (lastFrameTimeMs > 0.05) (1000.0 / lastFrameTimeMs.coerceAtLeast(16.0)) else 60.0
                try {
                    sleep(16)
                } catch (_: InterruptedException) {
                }
            }

            filamentEngine?.destroy()
            filamentEngine = null
            gles?.let { destroyGlesContext(it, program) }
            gles = null
            activeRendererBackend = "gles30"
        }

        private fun saveGlSnapshotPng(w: Int, h: Int, outputPath: String): Boolean {
            return try {
                val safeW = w.coerceAtLeast(64)
                val safeH = h.coerceAtLeast(64)
                val buf = ByteBuffer.allocateDirect(safeW * safeH * 4).order(ByteOrder.nativeOrder())
                GLES30.glPixelStorei(GLES30.GL_PACK_ALIGNMENT, 1)
                GLES30.glReadPixels(0, 0, safeW, safeH, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, buf)
                val rgba = ByteArray(safeW * safeH * 4)
                buf.rewind()
                buf.get(rgba)
                val pixels = IntArray(safeW * safeH)
                for (y in 0 until safeH) {
                    val srcRow = (safeH - 1 - y) * safeW * 4
                    val dstRow = y * safeW
                    for (x in 0 until safeW) {
                        val i = srcRow + x * 4
                        val r = rgba[i].toInt() and 0xFF
                        val g = rgba[i + 1].toInt() and 0xFF
                        val b = rgba[i + 2].toInt() and 0xFF
                        val a = 0xFF
                        pixels[dstRow + x] = (a shl 24) or (r shl 16) or (g shl 8) or b
                    }
                }
                val bmp = Bitmap.createBitmap(pixels, safeW, safeH, Bitmap.Config.ARGB_8888)
                val scaledW = 512
                val scaledH = ((safeH.toFloat() / safeW.toFloat()) * scaledW).toInt().coerceIn(220, 420)
                val scaled = Bitmap.createScaledBitmap(bmp, scaledW, scaledH, true)
                val outFile = File(outputPath)
                outFile.parentFile?.mkdirs()
                val tmp = File("${outFile.absolutePath}.tmp")
                FileOutputStream(tmp).use { fos ->
                    scaled.compress(Bitmap.CompressFormat.PNG, 92, fos)
                }
                if (tmp.exists()) {
                    if (outFile.exists()) outFile.delete()
                    tmp.renameTo(outFile)
                }
                if (scaled !== bmp) scaled.recycle()
                bmp.recycle()
                outFile.exists()
            } catch (_: Exception) {
                false
            }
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
                attribute vec3 aNormal;
                varying vec3 vColor;
                varying vec3 vNormal;
                varying vec3 vWorldPos;
                void main() {
                    vWorldPos = aPos;
                    vNormal = aNormal;
                    vColor = aColor;
                    gl_Position = uMvp * vec4(aPos, 1.0);
                }
            """.trimIndent()
            val fsSrc = """
                precision mediump float;
                uniform vec3 uCamPos;
                uniform vec3 uSunDir;
                uniform vec3 uSunColor;
                uniform vec3 uAmbient;
                uniform float uPointEnabled;
                uniform float uSpotEnabled;
                uniform float uMaterialMode;
                uniform float uUnlit;
                uniform float uNormalDebug;
                uniform vec3 uFogColor;
                uniform float uFogEnabled;
                uniform float uFogDensity;
                uniform float uToneMap;
                uniform float uShadowsEnabled;
                uniform float uThemeMode;
                varying vec3 vColor;
                varying vec3 vNormal;
                varying vec3 vWorldPos;
                float hash21(vec2 p) {
                    p = fract(p * vec2(123.34, 456.21));
                    p += dot(p, p + 45.32);
                    return fract(p.x * p.y);
                }
                float vnoise(vec2 p) {
                    vec2 i = floor(p);
                    vec2 f = fract(p);
                    f = f * f * (3.0 - 2.0 * f);
                    float a = hash21(i);
                    float b = hash21(i + vec2(1.0, 0.0));
                    float c = hash21(i + vec2(0.0, 1.0));
                    float d = hash21(i + vec2(1.0, 1.0));
                    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
                }
                float fbm(vec2 p) {
                    float v = 0.0;
                    float amp = 0.5;
                    for (int i = 0; i < 4; i++) {
                        v += amp * vnoise(p);
                        p = p * 2.03 + vec2(17.1, 31.7);
                        amp *= 0.5;
                    }
                    return v;
                }
                vec3 acesFilm(vec3 x) {
                    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
                }
                void main() {
                    if (uNormalDebug > 0.5) {
                        vec3 nn = normalize(vNormal) * 0.5 + 0.5;
                        gl_FragColor = vec4(nn, 1.0);
                        return;
                    }
                    if (uUnlit > 0.5) {
                        gl_FragColor = vec4(vColor, 1.0);
                        return;
                    }
                    vec3 N = normalize(vNormal);
                    vec3 V = normalize(uCamPos - vWorldPos);
                    vec3 albedo = vColor;
                    float roughness = 0.72;
                    float metallic = 0.0;

                    if (uThemeMode < 2.5) {
                        // Procedural multi-octave micro-detail & slope-triplanar PBR surface breakup
                        float nMacro = fbm(vWorldPos.xz * 0.22);
                        float nMicro = fbm(vWorldPos.xz * 1.45 + vWorldPos.y * 0.55);
                        float slope = clamp(1.0 - abs(N.y), 0.0, 1.0);
                        float strata = 0.5 + 0.5 * sin(vWorldPos.y * 3.8 + nMacro * 3.2);
                        vec3 rockCol = mix(vec3(0.24, 0.23, 0.22), vec3(0.42, 0.39, 0.35), strata * nMacro);
                        vec3 mossCol = mix(vec3(0.11, 0.19, 0.09), vec3(0.21, 0.29, 0.13), nMicro);
                        vec3 wetSoil = vec3(0.14, 0.11, 0.09);
                        float rockBlend = smoothstep(0.32, 0.72, slope);
                        float wetBlend = smoothstep(1.8, 0.0, vWorldPos.y);
                        vec3 envAlbedo = mix(mossCol, rockCol, rockBlend);
                        envAlbedo = mix(envAlbedo, wetSoil, wetBlend * 0.55);
                        albedo = mix(vColor * mix(0.84, 1.14, nMicro), envAlbedo, 0.42);
                        if (uThemeMode > 0.5 && uThemeMode < 1.5) {
                            // Sci-Fi brushed metallic response
                            albedo = mix(albedo, vec3(0.46, 0.52, 0.60), 0.38);
                            metallic = 0.45;
                            roughness = mix(0.24, 0.48, nMicro);
                        } else {
                            roughness = mix(0.28, 0.88, max(rockBlend * 0.6, 1.0 - wetBlend));
                        }
                        // Micro-normal perturbation so surfaces read tactile, never flat plastic
                        vec3 nPerturb = normalize(vec3(
                            fbm(vWorldPos.xz * 2.1 + vec2(0.05, 0.0)) - nMicro,
                            0.0,
                            fbm(vWorldPos.xz * 2.1 + vec2(0.0, 0.05)) - nMicro
                        ));
                        N = normalize(N + nPerturb * mix(0.22, 0.08, roughness));
                    }

                    if (uMaterialMode > 0.5 && uMaterialMode < 1.5) {
                        albedo = vec3(0.76, 0.72, 0.68); // clay matte
                        roughness = 0.90;
                    } else if (uMaterialMode >= 1.5) {
                        albedo = mix(vColor, vec3(0.84, 0.88, 0.94), 0.55); // metallic sheen
                        metallic = 0.65;
                        roughness = 0.25;
                    }

                    vec3 L = normalize(uSunDir);
                    float ndl = max(dot(N, L), 0.0);
                    if (uThemeMode >= 2.5) {
                        // Explicit Cartoon theme only
                        ndl = floor(ndl * 3.0 + 0.35) / 3.0;
                    }
                    float hemi = N.y * 0.5 + 0.5;
                    vec3 envBounce = mix(uAmbient * 0.58, uAmbient * 1.45, hemi);
                    float shadowFactor = 1.0;
                    if (uShadowsEnabled > 0.5) {
                        float valleyAo = clamp(0.55 + vWorldPos.y * 0.065, 0.55, 1.0);
                        shadowFactor = mix(0.62, 1.0, ndl) * valleyAo;
                    }
                    vec3 lit = albedo * (1.0 - metallic * 0.55) * (envBounce + uSunColor * ndl * 1.22 * shadowFactor);

                    // Schlick Fresnel + GGX-like specular lobe for wet rock, water & metals
                    vec3 H = normalize(L + V);
                    float ndh = max(dot(N, H), 0.0);
                    float ndv = max(dot(N, V), 0.0);
                    float shininess = mix(96.0, 10.0, roughness * roughness);
                    float fresnel = mix(0.04, 1.0, pow(1.0 - ndv, 5.0));
                    vec3 f0 = mix(vec3(0.04), albedo, metallic);
                    float spec = pow(ndh, shininess) * (1.0 - roughness * 0.65);
                    if (uThemeMode < 2.5) {
                        lit += mix(uSunColor, uSunColor * f0 * 2.2, metallic) * spec * (0.45 + fresnel * 0.9);
                        // Sky Fresnel rim bounce on grazing wet/metallic silhouettes
                        lit += uAmbient * fresnel * (1.0 - roughness * 0.65) * 0.55;
                    }
                    // Warm local point light
                    if (uPointEnabled > 0.5) {
                        vec3 pVec = vec3(0.0, 8.5, 0.0) - vWorldPos;
                        float pDist = length(pVec);
                        vec3 pDir = pVec / max(pDist, 0.001);
                        float att = 1.0 / (1.0 + 0.04 * pDist + 0.008 * pDist * pDist);
                        float pNdl = max(dot(N, pDir), 0.0);
                        lit += albedo * vec3(1.0, 0.72, 0.34) * pNdl * att * 1.45;
                    }
                    // Focused spot light toward valley center
                    if (uSpotEnabled > 0.5) {
                        vec3 sPos = vec3(6.0, 12.0, 8.0);
                        vec3 sDir = normalize(vec3(0.0, 2.5, 0.0) - sPos);
                        vec3 toFrag = normalize(vWorldPos - sPos);
                        float cosAng = dot(toFrag, sDir);
                        float cone = smoothstep(0.82, 0.94, cosAng);
                        float sNdl = max(dot(N, -toFrag), 0.0);
                        lit += albedo * vec3(0.65, 0.92, 1.0) * sNdl * cone * 1.8;
                    }
                    // Height-aware atmospheric haze (WEAT-001)
                    if (uFogEnabled > 0.5) {
                        float camDist = length(uCamPos - vWorldPos);
                        float heightFalloff = exp(-max(vWorldPos.y, 0.0) * 0.06);
                        float fogAmt = 1.0 - exp(-pow(camDist * uFogDensity * 0.075, 1.55));
                        lit = mix(lit, uFogColor, clamp(fogAmt * mix(0.65, 1.0, heightFalloff), 0.0, 0.85));
                    }
                    // Display tone mapping (ACES Filmic / Reinhard / Linear)
                    if (uToneMap < 0.5) {
                        lit = acesFilm(lit * 1.15);
                    } else if (uToneMap < 1.5) {
                        lit = lit / (lit + vec3(1.0));
                    }
                    gl_FragColor = vec4(clamp(lit, 0.0, 1.0), 1.0);
                }
            """.trimIndent()
            val vs = compileShader(GLES30.GL_VERTEX_SHADER, vsSrc)
            val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fsSrc)
            return GLES30.glCreateProgram().also { prog ->
                GLES30.glAttachShader(prog, vs)
                GLES30.glAttachShader(prog, fs)
                GLES30.glBindAttribLocation(prog, 0, "aPos")
                GLES30.glBindAttribLocation(prog, 1, "aColor")
                GLES30.glBindAttribLocation(prog, 2, "aNormal")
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
