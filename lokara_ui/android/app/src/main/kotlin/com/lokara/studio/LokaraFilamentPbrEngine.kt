package com.lokara.studio

import android.graphics.Bitmap
import android.graphics.BitmapFactory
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
import kotlin.math.asin
import kotlin.math.atan2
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
    private var customSkyboxPath: String? = null
    private var customSkyboxHorizon: FloatArray? = null
    private var lastWidth: Int = 0
    private var lastHeight: Int = 0

    val isReady: Boolean get() = engine != null && renderer != null && scene != null && view != null
    val hasGlbAsset: Boolean get() = activeAsset != null
    val activeSkyboxPhotoPath: String? get() = customSkyboxPath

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

                        val tSky = ny.coerceIn(0f, 1f).let { Math.pow(it.toDouble(), 0.52).toFloat() }
                        val tGnd = (-ny).coerceIn(0f, 1f).let { Math.pow(it.toDouble(), 0.55).toFloat() }
                        var r: Float
                        var g: Float
                        var b: Float
                        if (ny >= 0f) {
                            r = horizon[0] + (zenith[0] - horizon[0]) * tSky
                            g = horizon[1] + (zenith[1] - horizon[1]) * tSky
                            b = horizon[2] + (zenith[2] - horizon[2]) * tSky
                            // Layered soft coastal cumulus wisps near horizon & mid-sky
                            val c1 = (kotlin.math.sin((nx * 4.2 + nz * 2.8 + 0.6).toDouble()) *
                                kotlin.math.cos((nz * 3.7 - nx * 2.1).toDouble())).toFloat()
                            val c2 = (kotlin.math.sin((nx * 9.5 - nz * 7.2).toDouble()) *
                                kotlin.math.cos((nz * 8.1 + nx * 6.4).toDouble())).toFloat()
                            val rawCloud = (c1 * 0.65f + c2 * 0.35f) * 0.5f + 0.5f
                            val cloudBand = (ny.coerceIn(0f, 0.52f) / 0.52f) * (1f - (ny / 0.72f).coerceIn(0f, 1f))
                            val cloud = ((rawCloud - 0.54f) / 0.46f).coerceIn(0f, 1f) * cloudBand * 1.15f
                            r += (0.98f - r) * cloud * 0.62f
                            g += (0.96f - g) * cloud * 0.60f
                            b += (0.94f - b) * cloud * 0.56f
                        } else {
                            r = horizon[0] + (ground[0] - horizon[0]) * tGnd
                            g = horizon[1] + (ground[1] - horizon[1]) * tGnd
                            b = horizon[2] + (ground[2] - horizon[2]) * tGnd
                        }
                        // Crisp solar disc + warm Mie halo
                        val sunDot = (nx * sx + ny * sy + nz * sz).coerceIn(0f, 1f)
                        val halo = Math.pow(sunDot.toDouble(), 18.0).toFloat() * 0.34f
                        val disc = Math.pow(sunDot.toDouble(), 320.0).toFloat() * 1.0f
                        r = (r + sunColor[0] * (halo + disc)).coerceIn(0f, 1f)
                        g = (g + sunColor[1] * (halo + disc)).coerceIn(0f, 1f)
                        b = (b + sunColor[2] * (halo + disc)).coerceIn(0f, 1f)

                        // Convert sRGB sky -> linear RGB for Filament RGBA8 cubemap + ACES.
                        totalBuf.put((Math.pow(r.toDouble(), 2.2) * 255.0).toInt().coerceIn(0, 255).toByte())
                        totalBuf.put((Math.pow(g.toDouble(), 2.2) * 255.0).toInt().coerceIn(0, 255).toByte())
                        totalBuf.put((Math.pow(b.toDouble(), 2.2) * 255.0).toInt().coerceIn(0, 255).toByte())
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

    private data class SkyboxBuildResult(
        val texture: Texture,
        val zenith: FloatArray,
        val horizon: FloatArray,
        val ground: FloatArray
    )

    /**
     * Projects any real equirectangular panorama photo (`.jpg`/`.png`) onto a 6-face
     * `RGBA8` `SAMPLER_CUBEMAP` and derives average zenith/horizon/ground RGB so
     * Filament's SH `IndirectLight` and fog bounce match the real photograph.
     */
    private fun buildEquirectangularSkyboxCubemap(
        eng: Engine,
        imagePath: String
    ): SkyboxBuildResult? {
        val f = File(imagePath)
        if (!f.exists() || !f.canRead()) {
            initError = "Sky photo unreadable: $imagePath"
            return null
        }
        val opts = BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.ARGB_8888 }
        val bmp = BitmapFactory.decodeFile(f.absolutePath, opts) ?: run {
            initError = "Failed to decode sky photo: ${f.name}"
            return null
        }
        val bw = bmp.width
        val bh = bmp.height
        if (bw < 8 || bh < 8) {
            bmp.recycle()
            initError = "Sky photo too small (${bw}x${bh})"
            return null
        }
        val pixels = IntArray(bw * bh)
        bmp.getPixels(pixels, 0, bw, 0, 0, bw, bh)
        bmp.recycle()

        return try {
            val size = 256
            val tex = Texture.Builder()
                .width(size)
                .height(size)
                .levels(1)
                .sampler(Texture.Sampler.SAMPLER_CUBEMAP)
                .format(Texture.InternalFormat.RGBA8)
                .build(eng)
            val totalBuf = ByteBuffer.allocateDirect(size * size * 4 * 6).order(ByteOrder.nativeOrder())
            val twoPi = (Math.PI * 2.0)
            val pi = Math.PI

            var zR = 0.0; var zG = 0.0; var zB = 0.0; var zCnt = 0
            var hR = 0.0; var hG = 0.0; var hB = 0.0; var hCnt = 0
            var gR = 0.0; var gG = 0.0; var gB = 0.0; var gCnt = 0

            for (face in 0 until 6) {
                for (y in 0 until size) {
                    val v = 1.0f - (y + 0.5f) / size * 2.0f
                    for (x in 0 until size) {
                        val u = (x + 0.5f) / size * 2.0f - 1.0f
                        val dx: Float
                        val dy: Float
                        val dz: Float
                        when (face) {
                            0 -> { dx = 1f; dy = v; dz = -u }
                            1 -> { dx = -1f; dy = v; dz = u }
                            2 -> { dx = u; dy = 1f; dz = -v }
                            3 -> { dx = u; dy = -1f; dz = v }
                            4 -> { dx = u; dy = v; dz = 1f }
                            else -> { dx = -u; dy = v; dz = -1f }
                        }
                        val invLen = 1.0f / kotlin.math.sqrt((dx * dx + dy * dy + dz * dz).toDouble()).toFloat()
                        val nx = dx * invLen
                        val ny = (dy * invLen).coerceIn(-1f, 1f)
                        val nz = dz * invLen

                        val lon = atan2(nz.toDouble(), nx.toDouble())
                        val lat = asin(ny.toDouble())
                        val fu = ((lon / twoPi) + 0.5) * bw
                        val fv = (0.5 - (lat / pi)) * (bh - 1)

                        val x0 = ((fu.toInt() % bw) + bw) % bw
                        val x1 = (x0 + 1) % bw
                        val tx = (fu - kotlin.math.floor(fu)).toFloat()
                        val y0 = fv.toInt().coerceIn(0, bh - 1)
                        val y1 = (y0 + 1).coerceIn(0, bh - 1)
                        val ty = (fv - kotlin.math.floor(fv)).toFloat().coerceIn(0f, 1f)

                        val p00 = pixels[y0 * bw + x0]
                        val p10 = pixels[y0 * bw + x1]
                        val p01 = pixels[y1 * bw + x0]
                        val p11 = pixels[y1 * bw + x1]

                        val r0 = ((p00 shr 16) and 0xFF) * (1f - tx) + ((p10 shr 16) and 0xFF) * tx
                        val r1 = ((p01 shr 16) and 0xFF) * (1f - tx) + ((p11 shr 16) and 0xFF) * tx
                        val g0 = ((p00 shr 8) and 0xFF) * (1f - tx) + ((p10 shr 8) and 0xFF) * tx
                        val g1 = ((p01 shr 8) and 0xFF) * (1f - tx) + ((p11 shr 8) and 0xFF) * tx
                        val b0 = (p00 and 0xFF) * (1f - tx) + (p10 and 0xFF) * tx
                        val b1 = (p01 and 0xFF) * (1f - tx) + (p11 and 0xFF) * tx

                        val rf = (r0 * (1f - ty) + r1 * ty).coerceIn(0f, 255f)
                        val gf = (g0 * (1f - ty) + g1 * ty).coerceIn(0f, 255f)
                        val bf = (b0 * (1f - ty) + b1 * ty).coerceIn(0f, 255f)

                        val rLin = Math.pow((rf / 255f).toDouble(), 2.2)
                        val gLin = Math.pow((gf / 255f).toDouble(), 2.2)
                        val bLin = Math.pow((bf / 255f).toDouble(), 2.2)
                        totalBuf.put((rLin * 255.0).toInt().coerceIn(0, 255).toByte())
                        totalBuf.put((gLin * 255.0).toInt().coerceIn(0, 255).toByte())
                        totalBuf.put((bLin * 255.0).toInt().coerceIn(0, 255).toByte())
                        totalBuf.put(255.toByte())

                        // Subsample to estimate sky/horizon/ground linear average irradiance cleanly.
                        if (((x or y) and 7) == 0) {
                            if (ny > 0.35f) {
                                zR += rLin; zG += gLin; zB += bLin; zCnt++
                            } else if (ny < -0.35f) {
                                gR += rLin; gG += gLin; gB += bLin; gCnt++
                            } else {
                                hR += rLin; hG += gLin; hB += bLin; hCnt++
                            }
                        }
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

            val zenith = if (zCnt > 0) {
                floatArrayOf((zR / zCnt).toFloat(), (zG / zCnt).toFloat(), (zB / zCnt).toFloat())
            } else {
                floatArrayOf(0.24f, 0.48f, 0.80f)
            }
            val horizon = if (hCnt > 0) {
                floatArrayOf((hR / hCnt).toFloat(), (hG / hCnt).toFloat(), (hB / hCnt).toFloat())
            } else {
                floatArrayOf(0.72f, 0.78f, 0.84f)
            }
            val ground = if (gCnt > 0) {
                floatArrayOf((gR / gCnt).toFloat(), (gG / gCnt).toFloat(), (gB / gCnt).toFloat())
            } else {
                floatArrayOf(0.18f, 0.22f, 0.26f)
            }
            SkyboxBuildResult(tex, zenith, horizon, ground)
        } catch (t: Throwable) {
            initError = "Sky cubemap upload failed: ${t.message ?: t.javaClass.simpleName}"
            null
        }
    }

    /**
     * Installs or clears an equirectangular photographic skybox and updates Filament's
     * matching 3-band SH `IndirectLight` so water, rock, and metals reflect the photo.
     */
    fun setSkyboxPhotoPath(path: String?): Boolean {
        val eng = engine ?: run {
            // Remember path so applyLightingAndFog picks it up once initialized.
            customSkyboxPath = path?.takeIf { it.isNotBlank() && File(it).exists() }
            return customSkyboxPath != null || path.isNullOrBlank()
        }
        val scn = scene ?: return false
        if (path.isNullOrBlank()) {
            customSkyboxPath = null
            customSkyboxHorizon = null
            return true
        }
        val built = buildEquirectangularSkyboxCubemap(eng, path) ?: return false
        customSkyboxPath = path
        customSkyboxHorizon = built.horizon

        skybox?.let { eng.destroySkybox(it) }
        skyboxTexture?.let { eng.destroyTexture(it) }
        skyboxTexture = built.texture
        skybox = Skybox.Builder().environment(built.texture).build(eng)
        scn.skybox = skybox

        val avgR = (built.zenith[0] * 0.45f + built.horizon[0] * 0.40f + built.ground[0] * 0.15f).coerceIn(0.08f, 1.0f)
        val avgG = (built.zenith[1] * 0.45f + built.horizon[1] * 0.40f + built.ground[1] * 0.15f).coerceIn(0.08f, 1.0f)
        val avgB = (built.zenith[2] * 0.45f + built.horizon[2] * 0.40f + built.ground[2] * 0.15f).coerceIn(0.08f, 1.0f)
        val sh = floatArrayOf(
            avgR, avgG, avgB,
            (built.zenith[0] - built.ground[0]) * 0.42f,
            (built.zenith[1] - built.ground[1]) * 0.42f,
            (built.zenith[2] - built.ground[2]) * 0.42f,
            0.05f, 0.05f, 0.06f,
            0.04f, 0.04f, 0.03f,
            0.0f, 0.0f, 0.0f,
            0.0f, 0.0f, 0.0f,
            0.0f, 0.0f, 0.0f,
            0.0f, 0.0f, 0.0f,
            0.0f, 0.0f, 0.0f
        )
        indirectLight?.let { eng.destroyIndirectLight(it) }
        indirectLight = IndirectLight.Builder()
            .irradiance(3, sh)
            .intensity(48_000.0f)
            .build(eng)
        scn.indirectLight = indirectLight
        return true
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
                zenith = floatArrayOf(0.12f, 0.44f, 0.86f)
                horizon = floatArrayOf(0.68f, 0.82f, 0.94f)
                ground = floatArrayOf(0.16f, 0.24f, 0.30f)
            }
        }
        val customPath = customSkyboxPath
        val fogHorizon: FloatArray
        if (!customPath.isNullOrBlank() && File(customPath).exists() && skyboxTexture != null && customSkyboxHorizon != null) {
            fogHorizon = customSkyboxHorizon!!
        } else if (!customPath.isNullOrBlank() && File(customPath).exists() && setSkyboxPhotoPath(customPath)) {
            fogHorizon = customSkyboxHorizon ?: floatArrayOf(
                Math.pow(horizon[0].toDouble(), 2.2).toFloat(),
                Math.pow(horizon[1].toDouble(), 2.2).toFloat(),
                Math.pow(horizon[2].toDouble(), 2.2).toFloat()
            )
        } else {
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
                Skybox.Builder().color(
                    Math.pow(horizon[0].toDouble(), 2.2).toFloat(),
                    Math.pow(horizon[1].toDouble(), 2.2).toFloat(),
                    Math.pow(horizon[2].toDouble(), 2.2).toFloat(),
                    1.0f
                ).build(eng)
            }
            scn.skybox = skybox
            fogHorizon = floatArrayOf(
                Math.pow(horizon[0].toDouble(), 2.2).toFloat(),
                Math.pow(horizon[1].toDouble(), 2.2).toFloat(),
                Math.pow(horizon[2].toDouble(), 2.2).toFloat()
            )
        }

        val fog = View.FogOptions().apply {
            enabled = fogEnabled
            density = (fogDensity * 0.0055f).coerceIn(0.0008f, 0.011f)
            distance = 72.0f
            maximumOpacity = 0.24f
            heightFalloff = 0.14f
            color = floatArrayOf(fogHorizon[0], fogHorizon[1], fogHorizon[2])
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
            .contrast(1.12f)
            .saturation(1.16f)
            .exposure(0.0f)
            .build(eng)
        vw.colorGrading = colorGrading
    }

    /**
     * Returns an auto-framed orbit camera derived from the loaded GLB's real bounding box:
     * - Large landscapes (`radius > 12m`) use a low cinematic establishing shot.
     * - Compact imported props/TRELLIS.2 hero assets center cleanly around the object.
     */
    fun recommendedCameraFrame(): Map<String, Double>? {
        val asset = activeAsset ?: return null
        return try {
            val box = asset.boundingBox
            val cx = box.center[0].toDouble()
            val cz = box.center[2].toDouble()
            val hx = box.halfExtent[0].toDouble()
            val hy = box.halfExtent[1].toDouble()
            val hz = box.halfExtent[2].toDouble()
            val radius = kotlin.math.sqrt(hx * hx + hy * hy + hz * hz).coerceAtLeast(0.5)
            val isLandscape = radius > 12.0
            val hasHorizonSkirt = radius > 95.0
            val cy = if (isLandscape) {
                (box.center[1] * 0.55).toDouble().coerceIn(2.6, 8.0)
            } else {
                box.center[1].toDouble()
            }
            val dist = when {
                hasHorizonSkirt -> 44.0
                isLandscape -> (radius * 0.92).coerceIn(22.0, 56.0)
                else -> (radius * 2.6).coerceIn(2.0, 32.0)
            }
            val farPlane = (radius * 16.0).coerceIn(600.0, 2400.0)
            val nearPlane = (radius * 0.004).coerceIn(0.05, 0.5)
            val aspect = lastWidth.coerceAtLeast(1).toDouble() / lastHeight.coerceAtLeast(1).toDouble()
            camera?.setProjection(46.0, aspect, nearPlane, farPlane, Camera.Fov.VERTICAL)
            mapOf(
                "targetX" to cx,
                "targetY" to cy,
                "targetZ" to cz,
                "distance" to dist,
                "yaw" to if (isLandscape) 0.48 else 0.65,
                "pitch" to if (isLandscape) 0.17 else 0.28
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
                // Filament swapchain readPixels on Android SurfaceTexture already arrives
                // top-down on Mali-G68; flipping with (h - 1 - y) inverted key_vista.png
                // and caused downstream MiDaS/DepthAnything relief maps to be upside down.
                val srcRow = y * w * 4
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
        "skyboxPhotoPath" to (customSkyboxPath ?: ""),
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
            customSkyboxPath = null
            customSkyboxHorizon = null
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
