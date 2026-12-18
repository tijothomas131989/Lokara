package com.lokara.studio

import android.app.ActivityManager
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * MainActivity with zero synchronous startup I/O or diagnostics in onCreate()
 * (Constitution Part VI.1). Native Google Filament SurfaceTexture, MediaCodec,
 * and runtime environment channels register lazily on the Flutter engine.
 */
class MainActivity : FlutterActivity() {
    private var viewportPlugin: LokaraFilamentViewportPlugin? = null
    private var videoExporter: LokaraMediaCodecExporter? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        viewportPlugin = LokaraFilamentViewportPlugin(flutterEngine.renderer, this).also {
            it.register(flutterEngine)
        }
        videoExporter = LokaraMediaCodecExporter().also {
            it.register(flutterEngine)
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.lokara.studio/runtime_env"
        ).setMethodCallHandler { call, result ->
            if (call.method == "getRuntimeEnv") {
                val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                val memInfo = ActivityManager.MemoryInfo()
                am.getMemoryInfo(memInfo)
                val dataRoot = File(filesDir, "lokara_data").apply { mkdirs() }
                result.success(
                    mapOf(
                        "appDataDir" to dataRoot.absolutePath,
                        "totalRamMb" to (memInfo.totalMem / (1024L * 1024L)).toInt(),
                        "availRamMb" to (memInfo.availMem / (1024L * 1024L)).toInt()
                    )
                )
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onPause() {
        viewportPlugin?.onHostPause()
        super.onPause()
    }

    override fun onDestroy() {
        viewportPlugin?.onHostDestroy()
        videoExporter?.shutdown()
        super.onDestroy()
    }
}
