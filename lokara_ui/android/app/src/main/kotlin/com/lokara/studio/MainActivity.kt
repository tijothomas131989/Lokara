package com.lokara.studio

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * MainActivity with zero synchronous startup I/O or diagnostics in onCreate()
 * (Constitution Part VI.1). Native surface, MediaCodec, runtime telemetry, and
 * pause/resume + low-memory callbacks register cleanly on the Flutter engine.
 */
class MainActivity : FlutterActivity() {
    private var viewportPlugin: LokaraFilamentViewportPlugin? = null
    private var videoExporter: LokaraMediaCodecExporter? = null
    private var runtimeEnvChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        viewportPlugin = LokaraFilamentViewportPlugin(flutterEngine.renderer, this).also {
            it.register(flutterEngine)
        }
        videoExporter = LokaraMediaCodecExporter().also {
            it.register(flutterEngine)
        }
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.lokara.studio/runtime_env"
        )
        channel.setMethodCallHandler { call, result ->
            if (call.method == "getRuntimeEnv") {
                val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                val memInfo = ActivityManager.MemoryInfo()
                am.getMemoryInfo(memInfo)
                val dataRoot = File(filesDir, "lokara_data").apply { mkdirs() }
                val statFs = StatFs(dataRoot.absolutePath)
                val availStorageMb = (statFs.availableBytes / (1024L * 1024L)).toInt()
                result.success(
                    mapOf(
                        "appDataDir" to dataRoot.absolutePath,
                        "totalRamMb" to (memInfo.totalMem / (1024L * 1024L)).toInt(),
                        "availRamMb" to (memInfo.availMem / (1024L * 1024L)).toInt(),
                        "availStorageMb" to availStorageMb
                    )
                )
            } else {
                result.notImplemented()
            }
        }
        runtimeEnvChannel = channel
    }

    override fun onResume() {
        super.onResume()
        viewportPlugin?.onHostResume()
    }

    override fun onPause() {
        viewportPlugin?.onHostPause()
        super.onPause()
    }

    @Suppress("DEPRECATION")
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) {
            viewportPlugin?.onHostPause()
        }
        if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) {
            val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val memInfo = ActivityManager.MemoryInfo()
            am.getMemoryInfo(memInfo)
            val availMb = (memInfo.availMem / (1024L * 1024L)).toInt()
            mainHandler.post {
                runtimeEnvChannel?.invokeMethod(
                    "onMemoryPressure",
                    mapOf("level" to level, "availRamMb" to availMb)
                )
            }
        }
    }

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onLowMemory() {
        super.onLowMemory()
        viewportPlugin?.onHostPause()
        mainHandler.post {
            runtimeEnvChannel?.invokeMethod(
                "onMemoryPressure",
                mapOf("level" to 80, "availRamMb" to 256)
            )
        }
    }

    override fun onDestroy() {
        viewportPlugin?.onHostDestroy()
        videoExporter?.shutdown()
        super.onDestroy()
    }
}
