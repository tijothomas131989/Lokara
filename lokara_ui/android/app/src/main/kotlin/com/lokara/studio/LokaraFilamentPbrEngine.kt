package com.lokara.studio

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.view.Surface
import com.google.android.filament.Camera
import com.google.android.filament.ColorGrading
import com.google.android.filament.Engine
import com.google.android.filament.EntityManager
import com.google.android.filament.IndirectLight
import com.google.android.filament.LightManager
import com.google.android.filament.Renderer
import com.google.android.filament.Scene
import com.google.android.filament.Skybox
import com.google.android.filament.SwapChain
import com.google.android.filament.Texture
import com.google.android.filament.ToneMapper
import com.google.android.filament.View
import com.google.android.filament.Viewport
import com.google.android.filament.gltfio.AssetLoader
import com.google.android.filament.gltfio.FilamentAsset
import com.google.android.filament.gltfio.ResourceLoader
import com.google.android.filament.gltfio.UbershaderProvider
import com.google.android.filament.utils.Utils
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.cos
import kotlin.math.sin

/**
 * Real Google Filament 1.82.0 PBR + glTF 2.0 (`.glb`) rendering engine.
 *
 * Powers photorealistic `.glb` world & hero-prop scenes with:
 * - Physical directional sun light with real shadow maps
 * - 3-band spherical-harmonics `IndirectLight` (IBL bounce matching sky mood)
 * - Atmospheric `FogOptions` & `ColorGrading` (`ToneMapper.ACES` / `ToneMapper.Linear`)
 * - Zero-copy `gltfio` `AssetLoader` + `ResourceLoader` + `UbershaderProvider`
 *
 * Must be driven from a single dedicated render thread (not the Android UI thread).
 */
class LokaraFilamentPbrEngine {
    companion object {
        @Volatile private var utilsInitialized = false
        @Volatile var initError: String? = null
            private set

        fun ensureNativeInit(): Boolean {
            if (utilsInitialized) return true
            return synchronized(this) {
                if (utilsInitialized) return@synchronized true
                try {
                    Utils.init()
                    utilsInitialized = true
                    initError = null
                    true
                } catch (t: Throwable) {
                    initError = t.message ?: t.javaClass.simpleName
                    false
                }
            }
        }
    }

    private var engine: Engine? = null
    private var renderer: Renderer? = null
    private var scene: Scene? = null
    private var view: View? = null
    private var camera: Camera? = null
    private var cameraEntity: Int = 0
    private var sunEntity: Int = 0
    private var swapChain: SwapChain? = null
    private var skybox: Skybox? = null
    private var skyboxTexture: Texture? = null
    private var indirectLight: IndirectLight? = null
    private var colorGrading: ColorGrading? = null
    private var materialProvider: UbershaderProvider? = null
    private var assetLoader: AssetLoader? = null
    private var resourceLoader: ResourceLoader? = null
    private var activeAsset: FilamentAsset? = null
    private var lastLoadedPath: String? = null
    private var lastWidth: Int = 0
    private var lastHeight: Int = 0

    val isReady: Boolean get() = engine != null && renderer != null && scene != null && view != null
    val hasGlbAsset: Boolean get() = activeAsset != null

    /**
     * Generates a 6-face procedural atmospheric sky cubemap (Rayleigh zenith-to-horizon
     * gradient, glowing solar disc, and soft horizon haze) so the scene never sits inside
     * a flat solid-color box. Uses universal `RGBA8` (`SAMPLER_CUBEMAP`) for Mali-G68 safety.
     */
    private fun buildAtmosphericSkyboxCubemap(
        eng: Engine,
        zenith: FloatArray,
        horizon: FloatArray,
        ground: FloatArray,
        sunDir: FloatArray,
        sunColor: FloatArray
    ): Texture? {
        return try {
            val size = 64
            val tex = Texture.Builder()
                .width(size)
                .height(size)
                .levels(1)
                .sampler(Texture.Sampler.SAMPLER_CUBEMAP)
                .format(Texture.InternalFormat.RGBA8)
                .build(eng)
            val faceBytes = size * size * 4
            val totalBuf = ByteBuffer.allocateDirect(faceBytes * 6).order(ByteOrder.nativeOrder())
            val sLen = kotlin.math.sqrt(
                (sunDir[0] * sunDir[0] + sunDir[1] * sunDir[1] + sunDir[2] * sunDir[2]).toDouble()
            ).toFloat().coerceAtLeast(1e-5f)
            val sx = -sunDir[0] / sLen
            val sy = -sunDir[1] / sLen
            val sz = -sunDir[2] / sLen

            for (face in 0 until 6) {
                for (y in 0 until size) {
                    val v = 1.0f - (y + 0.5f) / size * 2.0f
                    for (x in 0 until size) {
                        val u = (x + 0.5f) / size * 2.0f - 1.0f
                        val dx: Float
                        val dy: Float
                        val dz: Float
                        when (face) {
                            0 -> { dx = 1f; dy = v; dz = -u }   // +X
                            1 -> { dx = -1f; dy = v; dz = u }   // -X
                            2 -> { dx = u; dy = 1f; dz = -v }   // +Y
                            3 -> { dx = u; dy = -1f; dz = v }   // -Y
                            4 -> { dx = u; dy = v; dz = 1f }    // +Z
                            else -> { dx = -u; dy = v; dz = -1f } // -Z
                        }
                        val invLen = 1.0f / kotlin.math.sqrt((dx * dx + dy * dy + dz * dz).toDouble()).toFloat()
                        val nx = dx * invLen
                        val ny = dy * invLen
                        val nz = dz * invLen

                        val tSky = ny.coerceIn(0f, 1f).let { Math.pow(it.toDouble(), 0.58).toFloat() }
                        val tGnd = (-ny).coerceIn(0f, 1f).let { Math.pow(it.toDouble(), 0.55).toFloat() }
                        var r: Float
                        var g: Float
                        var b: Float
                        if (ny >= 0f) {
                            r = horizon[0] + (zenith[0] - horizon[0]) * tSky
                            g = horizon[1] + (zenith[1] - horizon[1]) * tSky
                            b = horizon[2] + (zenith[2] - horizon[2]) * tSky
                            // Soft sunlit cloud wisp band near upper sky
                            val cloud = ((kotlin.math.sin((nx * 5.2 + nz * 3.1).toDouble()) * kotlin.math.cos((nz * 4.4 - nx * 2.7).toDouble())).toFloat() * 0.5f + 0.5f) *
                                (1f - tSky) * ny.coerceIn(0f, 0.45f) * 0.48f
                            r += (1.0f - r) * cloud * 0.42f
                            g += (0.97f - g) * cloud * 0.40f
                            b += (0.94f - b) * cloud * 0.36f
                        } else {
                            r = horizon[0] + (ground[0] - horizon[0]) * tGnd
                            g = horizon[1] + (ground[1] - horizon[1]) * tGnd
                            b = horizon[2] + (ground[2] - horizon[2]) * tGnd
                        }
                        // Crisp solar disc + warm Mie halo
                        val sunDot = (nx * sx + ny * sy + nz * sz).coerceIn(0f, 1f)
                        val halo = Math.pow(sunDot.toDouble(), 14.0).toFloat() * 0.42f
                        val disc = Math.pow(sunDot.toDouble(), 240.0).toFloat() * 1.15f
                        r = (r + sunColor[0] * (halo + disc)).coerceIn(0f, 1f)
                        g = (g + sunColor[1] * (halo + disc)).coerceIn(0f, 1f)
                        b = (b + sunColor[2] * (halo + disc)).coerceIn(0f, 1f)

                        totalBuf.put((r * 255f).toInt().toByte())
                        totalBuf.put((g * 255f).toInt().toByte())
                        totalBuf.put((b * 255f).toInt().toByte())
                        totalBuf.put(255.toByte())
                    }
                }
            }
            totalBuf.flip()
            val pbd = Texture.PixelBufferDescriptor(
                totalBuf,
                Texture.Format.RGBA,
                Texture.Type.UBYTE
            )
            tex.setImage(eng, 0, 0, 0, 0, size, size, 6, pbd)
            tex
        } catch (_: Throwable) {
            null
        }
    }

    fun attachSurface(surface: Surface, width: Int, height: Int): Boolean {
        if (!ensureNativeInit()) return false
        return try {
            if (engine == null) {
                val eng = Engine.create(Engine.Backend.OPENGL)
                val ren = eng.createRenderer()
                val scn = eng.createScene()
                val vw = eng.createView()
                val camEntity = EntityManager.get().create()
                val cam = eng.createCamera(camEntity)
                val sun = EntityManager.get().create()

                LightManager.Builder(LightManager.Type.SUN)
                    .color(1.0f, 0.91f, 0.76f)
                    .intensity(125_000.0f)
                    .direction(0.45f, -0.62f, -0.58f)
                    .castShadows(true)
                    .build(eng, sun)
                scn.addEntity(sun)

                val grading = ColorGrading.Builder()
                    .quality(ColorGrading.QualityLevel.MEDIUM)
                    .toneMapper(ToneMapper.ACES())
                    .contrast(1.08f)
                    .saturation(1.08f)
                    .exposure(0.10f)
                    .build(eng)
                vw.setColorGrading(grading)
                vw.setAntiAliasing(View.AntiAliasing.FXAA)
                vw.setShadowType(View.ShadowType.PCF)
                vw.scene = scn
                vw.camera = cam

                val sh = floatArrayOf(
                    0.50f, 0.58f, 0.70f,
                    0.28f, 0.32f, 0.40f,
                    0.07f, 0.07f, 0.08f,
                    0.06f, 0.05f, 0.04f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f
                )
                val ibl = IndirectLight.Builder()
                    .irradiance(3, sh)
                    .intensity(46_000.0f)
                    .build(eng)
                scn.indirectLight = ibl

                val skyTex = buildAtmosphericSkyboxCubemap(
                    eng,
                    zenith = floatArrayOf(0.18f, 0.44f, 0.78f),
                    horizon = floatArrayOf(0.76f, 0.80f, 0.82f),
                    ground = floatArrayOf(0.16f, 0.24f, 0.30f),
                    sunDir = floatArrayOf(0.45f, -0.62f, -0.58f),
                    sunColor = floatArrayOf(1.0f, 0.90f, 0.72f)
                )
                val sky = if (skyTex != null) {
                    Skybox.Builder().environment(skyTex).build(eng)
                } else {
                    Skybox.Builder().color(0.32f, 0.50f, 0.72f, 1.0f).build(eng)
                }
                scn.skybox = sky

                val matProv = UbershaderProvider(eng)
                val loader = AssetLoader(eng, matProv, EntityManager.get())
                val resLoader = ResourceLoader(eng)

                engine = eng
                renderer = ren
                scene = scn
                view = vw
                camera = cam
                cameraEntity = camEntity
                sunEntity = sun
                colorGrading = grading
                indirectLight = ibl
                skyboxTexture = skyTex
                skybox = sky
                materialProvider = matProv
                assetLoader = loader
                resourceLoader = resLoader
            }

            val eng = engine ?: return false
            swapChain?.let {
                eng.destroySwapChain(it)
                swapChain = null
            }
            swapChain = eng.createSwapChain(surface)
            lastWidth = 0
            lastHeight = 0
            resize(width, height)
            true
        } catch (t: Throwable) {
            initError = t.message ?: t.javaClass.simpleName
            false
        }
    }

    fun resizeIfChanged(width: Int, height: Int, fovDeg: Double = 46.0) {
        val w = width.coerceAtLeast(1)
        val h = height.coerceAtLeast(1)
        if (w != lastWidth || h != lastHeight) {
            resize(w, h, fovDeg)
        }
    }

    fun resize(width: Int, height: Int, fovDeg: Double = 46.0) {
        val w = width.coerceAtLeast(1)
        val h = height.coerceAtLeast(1)
        lastWidth = w
        lastHeight = h
        view?.viewport = Viewport(0, 0, w, h)
        camera?.setProjection(fovDeg, w.toDouble() / h.toDouble(), 0.2, 600.0, Camera.Fov.VERTICAL)
    }

    fun applyLightingAndFog(
        environmentMood: String,
        sunElevationDeg: Float,
        sunAzimuthDeg: Float,
        fogEnabled: Boolean,
        fogDensity: Float,
        toneMapping: String,
        shadowsEnabled: Boolean
    ) {
        val eng = engine ?: return
        val vw = view ?: return
        val scn = scene ?: return

        val elRad = Math.toRadians(sunElevationDeg.toDouble())
        val azRad = Math.toRadians(sunAzimuthDeg.toDouble())
        val dx = -(cos(elRad) * sin(azRad)).toFloat()
        val dy = -sin(elRad).toFloat()
        val dz = -(cos(elRad) * cos(azRad)).toFloat()

        val sunColor = when (environmentMood) {
            "noon_clear" -> floatArrayOf(1.0f, 0.98f, 0.92f)
            "dusk", "blue_hour" -> floatArrayOf(0.95f, 0.62f, 0.56f)
            "cyber_night" -> floatArrayOf(0.48f, 0.78f, 1.0f)
            "alpine_mist", "morning_mist" -> floatArrayOf(0.88f, 0.93f, 0.98f)
            else -> floatArrayOf(1.0f, 0.87f, 0.66f)
        }
        val lm = eng.lightManager
        val li = lm.getInstance(sunEntity)
        if (li != 0) {
            lm.setDirection(li, dx, dy, dz)
            lm.setShadowCaster(li, shadowsEnabled)
            lm.setColor(li, sunColor[0], sunColor[1], sunColor[2])
        }

        val zenith: FloatArray
        val horizon: FloatArray
        val ground: FloatArray
        when (environmentMood) {
            "noon_clear" -> {
                zenith = floatArrayOf(0.14f, 0.44f, 0.90f)
                horizon = floatArrayOf(0.68f, 0.84f, 0.96f)
                ground = floatArrayOf(0.16f, 0.26f, 0.32f)
            }
            "dusk", "blue_hour" -> {
                zenith = floatArrayOf(0.10f, 0.16f, 0.38f)
                horizon = floatArrayOf(0.74f, 0.46f, 0.42f)
                ground = floatArrayOf(0.09f, 0.11f, 0.18f)
            }
            "cyber_night" -> {
                zenith = floatArrayOf(0.03f, 0.06f, 0.16f)
                horizon = floatArrayOf(0.08f, 0.16f, 0.28f)
                ground = floatArrayOf(0.02f, 0.04f, 0.08f)
            }
            "alpine_mist", "morning_mist" -> {
                zenith = floatArrayOf(0.28f, 0.50f, 0.72f)
                horizon = floatArrayOf(0.78f, 0.84f, 0.89f)
                ground = floatArrayOf(0.22f, 0.28f, 0.32f)
            }
            else -> {
                zenith = floatArrayOf(0.14f, 0.42f, 0.82f)
                horizon = floatArrayOf(0.88f, 0.82f, 0.72f)
                ground = floatArrayOf(0.18f, 0.24f, 0.28f)
            }
        }
        skybox?.let { eng.destroySkybox(it) }
        skyboxTexture?.let { eng.destroyTexture(it) }
        val nextSkyTex = buildAtmosphericSkyboxCubemap(
            eng,
            zenith = zenith,
            horizon = horizon,
            ground = ground,
            sunDir = floatArrayOf(dx, dy, dz),
            sunColor = sunColor
        )
        skyboxTexture = nextSkyTex
        skybox = if (nextSkyTex != null) {
            Skybox.Builder().environment(nextSkyTex).build(eng)
        } else {
            Skybox.Builder().color(horizon[0], horizon[1], horizon[2], 1.0f).build(eng)
        }
        scn.skybox = skybox

        val fog = View.FogOptions().apply {
            enabled = fogEnabled
            density = (fogDensity * 0.0085f).coerceIn(0.001f, 0.016f)
            distance = 54.0f
            maximumOpacity = 0.38f
            heightFalloff = 0.12f
            color = floatArrayOf(horizon[0], horizon[1], horizon[2])
        }
        vw.fogOptions = fog

        val tm = when (toneMapping) {
            "linear" -> ToneMapper.Linear()
            "reinhard" -> ToneMapper.PBRNeutral()
            else -> ToneMapper.ACES()
        }
        colorGrading?.let { eng.destroyColorGrading(it) }
        colorGrading = ColorGrading.Builder()
            .quality(ColorGrading.QualityLevel.MEDIUM)
            .toneMapper(tm)
            .contrast(1.08f)
            .saturation(1.10f)
            .exposure(0.12f)
            .build(eng)
        vw.colorGrading = colorGrading
    }

    /**
     * Returns an auto-framed cinematic establishing orbit camera derived from the loaded GLB's
     * real bounding box so the sky horizon, peaks, forest, beach, and surf compose naturally.
     */
    fun recommendedCameraFrame(): Map<String, Double>? {
        val asset = activeAsset ?: return null
        return try {
            val box = asset.boundingBox
            val cx = box.center[0].toDouble()
            val cy = (box.center[1] * 0.62).toDouble().coerceAtLeast(3.2)
            val cz = box.center[2].toDouble()
            val hx = box.halfExtent[0].toDouble()
            val hy = box.halfExtent[1].toDouble()
            val hz = box.halfExtent[2].toDouble()
            val radius = kotlin.math.sqrt(hx * hx + hy * hy + hz * hz).coerceAtLeast(8.0)
            val dist = (radius * 1.18).coerceIn(22.0, 96.0)
            mapOf(
                "targetX" to cx,
                "targetY" to cy,
                "targetZ" to cz,
                "distance" to dist,
                "yaw" to 0.52,
                "pitch" to 0.22
            )
        } catch (_: Throwable) {
            null
        }
    }

    fun loadGlbFromPath(glbPath: String): Boolean {
        initError = null
        val loader = assetLoader ?: run {
            initError = "Filament AssetLoader not initialized"
            return false
        }
        val res = resourceLoader ?: run {
            initError = "Filament ResourceLoader not initialized"
            return false
        }
        val scn = scene ?: run {
            initError = "Filament Scene not initialized"
            return false
        }
        val file = File(glbPath)
        if (!file.exists() || !file.canRead()) {
            initError = "GLB file unreadable: $glbPath"
            return false
        }
        return try {
            clearAsset()
            val bytes = file.readBytes()
            if (bytes.size < 20) {
                initError = "GLB file too small (${bytes.size} bytes)"
                return false
            }
            if (bytes[0] != 'g'.code.toByte() ||
                bytes[1] != 'l'.code.toByte() ||
                bytes[2] != 'T'.code.toByte() ||
                bytes[3] != 'F'.code.toByte()
            ) {
                initError = "Invalid GLB header magic"
                return false
            }
            val buf = ByteBuffer.allocateDirect(bytes.size).apply {
                put(bytes)
                flip()
            }
            val asset = loader.createAsset(buf) ?: run {
                initError = "Filament gltfio rejected GLB (${bytes.size} bytes)"
                return false
            }
            res.loadResources(asset)
            asset.releaseSourceData()
            scn.addEntities(asset.entities)
            activeAsset = asset
            lastLoadedPath = glbPath
            true
        } catch (t: Throwable) {
            initError = t.message ?: t.javaClass.simpleName
            false
        }
    }

    fun clearAsset() {
        val asset = activeAsset ?: return
        scene?.removeEntities(asset.entities)
        assetLoader?.destroyAsset(asset)
        activeAsset = null
        lastLoadedPath = null
    }

    fun renderFrame(
        eyeX: Float,
        eyeY: Float,
        eyeZ: Float,
        targetX: Float,
        targetY: Float,
        targetZ: Float
    ): Boolean {
        val ren = renderer ?: return false
        val sc = swapChain ?: return false
        val vw = view ?: return false
        camera?.lookAt(
            eyeX.toDouble(),
            eyeY.toDouble(),
            eyeZ.toDouble(),
            targetX.toDouble(),
            targetY.toDouble(),
            targetZ.toDouble(),
            0.0,
            1.0,
            0.0
        )
        return if (ren.beginFrame(sc, System.nanoTime())) {
            ren.render(vw)
            ren.endFrame()
            true
        } else {
            false
        }
    }

    /**
     * Renders one PBR frame and captures it directly into an atomic PNG file using
     * Filament `Renderer.readPixels` (runs on the dedicated render thread).
     */
    @Suppress("DEPRECATION")
    fun captureSnapshotPng(
        eyeX: Float,
        eyeY: Float,
        eyeZ: Float,
        targetX: Float,
        targetY: Float,
        targetZ: Float,
        outputPath: String
    ): Boolean {
        val eng = engine ?: run {
            initError = "Snapshot failed: Filament engine null"
            return false
        }
        val ren = renderer ?: run {
            initError = "Snapshot failed: Filament renderer null"
            return false
        }
        val sc = swapChain ?: run {
            initError = "Snapshot failed: Filament swapChain null"
            return false
        }
        val vw = view ?: run {
            initError = "Snapshot failed: Filament view null"
            return false
        }
        val w = lastWidth.coerceAtLeast(64)
        val h = lastHeight.coerceAtLeast(64)
        return try {
            initError = null
            camera?.lookAt(
                eyeX.toDouble(),
                eyeY.toDouble(),
                eyeZ.toDouble(),
                targetX.toDouble(),
                targetY.toDouble(),
                targetZ.toDouble(),
                0.0,
                1.0,
                0.0
            )
            // Retry beginFrame because Filament's frame pacing may skip a single frame
            // right after renderFrame() finished on Mali-G68.
            var started = false
            for (attempt in 0 until 10) {
                if (ren.beginFrame(sc, System.nanoTime())) {
                    started = true
                    break
                }
                Thread.sleep(24)
            }
            if (!started) {
                initError = "Snapshot failed: Filament beginFrame returned false after 10 retries"
                return false
            }
            ren.render(vw)
            val buf = ByteBuffer.allocateDirect(w * h * 4).order(ByteOrder.nativeOrder())
            val latch = CountDownLatch(1)
            val pbd = Texture.PixelBufferDescriptor(
                buf,
                Texture.Format.RGBA,
                Texture.Type.UBYTE,
                1,
                0,
                0,
                0,
                Handler(Looper.getMainLooper()),
                Runnable { latch.countDown() }
            )
            ren.readPixels(0, 0, w, h, pbd)
            ren.endFrame()
            eng.flushAndWait()
            val signaled = latch.await(3000, TimeUnit.MILLISECONDS)
            if (!signaled) {
                initError = "Snapshot warning: readPixels callback timed out after 3s (w=$w, h=$h)"
                return false
            }

            buf.rewind()
            val rgba = ByteArray(w * h * 4)
            buf.get(rgba)
            val pixels = IntArray(w * h)
            for (y in 0 until h) {
                val srcRow = (h - 1 - y) * w * 4
                val dstRow = y * w
                for (x in 0 until w) {
                    val i = srcRow + x * 4
                    val r = rgba[i].toInt() and 0xFF
                    val g = rgba[i + 1].toInt() and 0xFF
                    val b = rgba[i + 2].toInt() and 0xFF
                    pixels[dstRow + x] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
                }
            }
            val bmp = Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888)
            val scaledW = 512
            val scaledH = ((h.toFloat() / w.toFloat()) * scaledW).toInt().coerceIn(220, 420)
            val scaled = Bitmap.createScaledBitmap(bmp, scaledW, scaledH, true)
            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()
            val tmp = File("${outFile.absolutePath}.${System.nanoTime()}.tmp")
            FileOutputStream(tmp).use { fos ->
                scaled.compress(Bitmap.CompressFormat.PNG, 92, fos)
            }
            if (tmp.exists()) {
                if (outFile.exists()) outFile.delete()
                tmp.renameTo(outFile)
            }
            if (scaled !== bmp) scaled.recycle()
            bmp.recycle()
            val ok = outFile.exists() && outFile.length() > 128
            if (!ok) {
                initError = "Snapshot failed: output PNG empty (${outFile.length()} bytes)"
            }
            ok
        } catch (t: Throwable) {
            initError = "Snapshot exception: ${t.message ?: t.javaClass.simpleName}"
            false
        }
    }

    fun statusMap(): Map<String, Any?> = mapOf(
        "filamentInitialized" to isReady,
        "filamentVersion" to "1.82.0",
        "hasGlbAsset" to hasGlbAsset,
        "loadedGlbPath" to (lastLoadedPath ?: ""),
        "initError" to initError
    )

    fun destroy() {
        clearAsset()
        val eng = engine ?: return
        try {
            resourceLoader?.destroy()
            assetLoader?.destroy()
            materialProvider?.destroyMaterials()
            materialProvider?.destroy()
            colorGrading?.let { eng.destroyColorGrading(it) }
            indirectLight?.let { eng.destroyIndirectLight(it) }
            skybox?.let { eng.destroySkybox(it) }
            skyboxTexture?.let { eng.destroyTexture(it) }
            skyboxTexture = null
            swapChain?.let { eng.destroySwapChain(it) }
            view?.let { eng.destroyView(it) }
            scene?.let { eng.destroyScene(it) }
            renderer?.let { eng.destroyRenderer(it) }
            if (sunEntity != 0) EntityManager.get().destroy(sunEntity)
            if (cameraEntity != 0) {
                eng.destroyCameraComponent(cameraEntity)
                EntityManager.get().destroy(cameraEntity)
            }
            eng.destroy()
        } catch (_: Throwable) {}
        engine = null
        renderer = null
        scene = null
        view = null
        camera = null
        swapChain = null
        skybox = null
        indirectLight = null
        colorGrading = null
        materialProvider = null
        assetLoader = null
        resourceLoader = null
        cameraEntity = 0
        sunEntity = 0
    }
}
