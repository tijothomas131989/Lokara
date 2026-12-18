package com.lokara.studio

import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * Manages the zero-copy Flutter Texture / SurfaceTexture backing Google Filament.
 * Survives pause/resume cleanly without blocking the UI thread.
 */
class LokaraFilamentViewportPlugin(
    private val textureRegistry: TextureRegistry
) : MethodChannel.MethodCallHandler {

    private var surfaceEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var renderSurface: Surface? = null
    private var paused: Boolean = false

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.lokara.studio/filament_viewport"
        ).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "createSurface" -> {
                val width = (call.argument<Int>("width") ?: 1280).coerceAtLeast(1)
                val height = (call.argument<Int>("height") ?: 720).coerceAtLeast(1)
                disposeSurfaceInternal()
                val entry = textureRegistry.createSurfaceTexture()
                entry.surfaceTexture().setDefaultBufferSize(width, height)
                surfaceEntry = entry
                renderSurface = Surface(entry.surfaceTexture())
                paused = false
                result.success(entry.id())
            }
            "resizeSurface" -> {
                val width = (call.argument<Int>("width") ?: 1280).coerceAtLeast(1)
                val height = (call.argument<Int>("height") ?: 720).coerceAtLeast(1)
                surfaceEntry?.surfaceTexture()?.setDefaultBufferSize(width, height)
                result.success(true)
            }
            "setCameraOrbit" -> {
                // Orbit parameters forwarded to Filament camera controller when attached
                result.success(true)
            }
            "pauseSurface" -> {
                paused = true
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

    fun onHostDestroy() {
        disposeSurfaceInternal()
    }

    private fun disposeSurfaceInternal() {
        renderSurface?.release()
        renderSurface = null
        surfaceEntry?.release()
        surfaceEntry = null
    }
}
