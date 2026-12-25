package com.lokara.studio

import android.graphics.Bitmap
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
                    .color(1.0f, 0.91f, 0.78f)
                    .intensity(110_000.0f)
                    .direction(0.45f, -0.68f, -0.55f)
                    .castShadows(true)
                    .build(eng, sun)
                scn.addEntity(sun)

                val grading = ColorGrading.Builder()
                    .quality(ColorGrading.QualityLevel.MEDIUM)
                    .toneMapper(ToneMapper.ACES())
                    .build(eng)
                vw.setColorGrading(grading)
                vw.setAntiAliasing(View.AntiAliasing.FXAA)
                vw.setShadowType(View.ShadowType.PCF)
                vw.scene = scn
                vw.camera = cam

                val sh = floatArrayOf(
                    0.48f, 0.55f, 0.66f,
                    0.26f, 0.30f, 0.38f,
                    0.06f, 0.06f, 0.07f,
                    0.05f, 0.05f, 0.06f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f,
                    0.0f, 0.0f, 0.0f
                )
                val ibl = IndirectLight.Builder()
                    .irradiance(3, sh)
                    .intensity(42_000.0f)
                    .build(eng)
                scn.indirectLight = ibl

                val sky = Skybox.Builder()
                    .color(0.28f, 0.44f, 0.66f, 1.0f)
                    .build(eng)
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

        val lm = eng.lightManager
        val li = lm.getInstance(sunEntity)
        if (li != 0) {
            lm.setDirection(li, dx, dy, dz)
            lm.setShadowCaster(li, shadowsEnabled)
            when (environmentMood) {
                "noon_clear" -> lm.setColor(li, 1.0f, 0.98f, 0.92f)
                "dusk", "blue_hour" -> lm.setColor(li, 0.85f, 0.62f, 0.82f)
                "cyber_night" -> lm.setColor(li, 0.48f, 0.78f, 1.0f)
                "alpine_mist", "morning_mist" -> lm.setColor(li, 0.88f, 0.93f, 0.98f)
                else -> lm.setColor(li, 1.0f, 0.86f, 0.66f)
            }
        }

        val skyColor = when (environmentMood) {
            "noon_clear" -> floatArrayOf(0.32f, 0.56f, 0.86f, 1.0f)
            "dusk", "blue_hour" -> floatArrayOf(0.14f, 0.14f, 0.30f, 1.0f)
            "cyber_night" -> floatArrayOf(0.04f, 0.07f, 0.15f, 1.0f)
            "alpine_mist", "morning_mist" -> floatArrayOf(0.36f, 0.44f, 0.52f, 1.0f)
            else -> floatArrayOf(0.28f, 0.40f, 0.56f, 1.0f)
        }
        skybox?.let { eng.destroySkybox(it) }
        skybox = Skybox.Builder().color(skyColor).build(eng)
        scn.skybox = skybox

        val fog = View.FogOptions().apply {
            enabled = fogEnabled
            density = (fogDensity * 0.022f).coerceIn(0.001f, 0.04f)
            distance = 18.0f
            maximumOpacity = 0.72f
            heightFalloff = 0.16f
            color = floatArrayOf(skyColor[0], skyColor[1], skyColor[2])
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
            .build(eng)
        vw.colorGrading = colorGrading
    }

    /**
     * Returns an auto-framed orbit camera derived from the loaded GLB's real bounding box
     * so large 92m+ coastal/mountain worlds never clip inside terrain or trees on frame 1.
     */
    fun recommendedCameraFrame(): Map<String, Double>? {
        val asset = activeAsset ?: return null
        return try {
            val box = asset.boundingBox
            val cx = box.center[0].toDouble()
            val cy = (box.center[1] * 0.55).toDouble()
            val cz = box.center[2].toDouble()
            val hx = box.halfExtent[0].toDouble()
            val hy = box.halfExtent[1].toDouble()
            val hz = box.halfExtent[2].toDouble()
            val radius = kotlin.math.sqrt(hx * hx + hy * hy + hz * hz).coerceAtLeast(8.0)
            val dist = (radius * 1.45).coerceIn(22.0, 118.0)
            mapOf(
                "targetX" to cx,
                "targetY" to cy,
                "targetZ" to cz,
                "distance" to dist,
                "yaw" to 0.58,
                "pitch" to 0.38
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
        val eng = engine ?: return false
        val ren = renderer ?: return false
        val sc = swapChain ?: return false
        val vw = view ?: return false
        val w = lastWidth.coerceAtLeast(64)
        val h = lastHeight.coerceAtLeast(64)
        return try {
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
            if (!ren.beginFrame(sc, System.nanoTime())) return false
            ren.render(vw)
            val buf = ByteBuffer.allocateDirect(w * h * 4).order(ByteOrder.nativeOrder())
            val pbd = Texture.PixelBufferDescriptor(
                buf,
                Texture.Format.RGBA,
                Texture.Type.UBYTE
            )
            ren.readPixels(0, 0, w, h, pbd)
            ren.endFrame()
            eng.flushAndWait()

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
            outFile.exists()
        } catch (t: Throwable) {
            initError = t.message ?: t.javaClass.simpleName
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
