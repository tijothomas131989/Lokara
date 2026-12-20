package com.lokara.studio

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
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
    private var lastCpuTotal: Long = 0L
    private var lastCpuIdle: Long = 0L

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
            when (call.method) {
                "getRuntimeEnv" -> {
                    val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val memInfo = ActivityManager.MemoryInfo()
                    am.getMemoryInfo(memInfo)
                    val dataRoot = File(filesDir, "lokara_data").apply { mkdirs() }
                    val statFs = StatFs(dataRoot.absolutePath)
                    val availStorageMb = (statFs.availableBytes / (1024L * 1024L)).toInt()
                    val totalStorageMb = (statFs.totalBytes / (1024L * 1024L)).toInt()
                    result.success(
                        mapOf(
                            "appDataDir" to dataRoot.absolutePath,
                            "totalRamMb" to (memInfo.totalMem / (1024L * 1024L)).toInt(),
                            "availRamMb" to (memInfo.availMem / (1024L * 1024L)).toInt(),
                            "availStorageMb" to availStorageMb,
                            "totalStorageMb" to totalStorageMb
                        )
                    )
                }
                "getDeviceTelemetry" -> {
                    result.success(collectDeviceTelemetry())
                }
                "openFeedbackEmail" -> {
                    val subject = call.argument<String>("subject") ?: "LOKARA Feedback"
                    val body = call.argument<String>("body") ?: ""
                    val ok = try {
                        val intent = Intent(Intent.ACTION_SENDTO).apply {
                            data = Uri.parse("mailto:")
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                            putExtra(Intent.EXTRA_TEXT, body)
                        }
                        if (intent.resolveActivity(packageManager) != null) {
                            startActivity(intent)
                            true
                        } else {
                            false
                        }
                    } catch (_: Exception) {
                        false
                    }
                    result.success(ok)
                }
                else -> result.notImplemented()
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

    private fun readCpuUsagePct(): Double? {
        return try {
            val line = File("/proc/stat").bufferedReader().use { it.readLine() } ?: return null
            if (!line.startsWith("cpu ")) return null
            val parts = line.trim().split(Regex("\\s+")).drop(1).mapNotNull { it.toLongOrNull() }
            if (parts.size < 4) return null
            val idle = parts[3] + (parts.getOrNull(4) ?: 0L)
            val total = parts.sum()
            val pct = if (lastCpuTotal > 0L && total > lastCpuTotal) {
                val deltaTotal = total - lastCpuTotal
                val deltaIdle = (idle - lastCpuIdle).coerceAtLeast(0L)
                ((deltaTotal - deltaIdle).toDouble() / deltaTotal.toDouble() * 100.0)
                    .coerceIn(0.0, 100.0)
            } else {
                null
            }
            lastCpuTotal = total
            lastCpuIdle = idle
            pct
        } catch (_: Exception) {
            null
        }
    }

    private fun collectDeviceTelemetry(): Map<String, Any?> {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memInfo = ActivityManager.MemoryInfo()
        am.getMemoryInfo(memInfo)

        val dbgMem = Debug.MemoryInfo()
        Debug.getMemoryInfo(dbgMem)
        val appPssMb = (dbgMem.totalPss / 1024)

        val dataRoot = File(filesDir, "lokara_data").apply { mkdirs() }
        val statFs = StatFs(dataRoot.absolutePath)
        val totalStorageMb = (statFs.totalBytes / (1024L * 1024L)).toInt()
        val availStorageMb = (statFs.availableBytes / (1024L * 1024L)).toInt()

        val batteryIntent = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val rawTemp = batteryIntent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
            ?: Int.MIN_VALUE
        val batteryTempC: Double? = if (rawTemp != Int.MIN_VALUE && rawTemp > -200 && rawTemp < 1200) {
            rawTemp / 10.0
        } else {
            null
        }

        val thermalStatus = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                when (pm.currentThermalStatus) {
                    PowerManager.THERMAL_STATUS_NONE -> "Cool"
                    PowerManager.THERMAL_STATUS_LIGHT -> "Normal"
                    PowerManager.THERMAL_STATUS_MODERATE -> "Warm"
                    PowerManager.THERMAL_STATUS_SEVERE -> "Hot"
                    PowerManager.THERMAL_STATUS_CRITICAL -> "Critical"
                    PowerManager.THERMAL_STATUS_EMERGENCY,
                    PowerManager.THERMAL_STATUS_SHUTDOWN -> "Shutdown"
                    else -> "Normal"
                }
            } catch (_: Exception) {
                "Normal"
            }
        } else {
            if (batteryTempC != null && batteryTempC >= 43.0) "Warm" else "Cool"
        }

        val manufacturer = Build.MANUFACTURER.orEmpty().replaceFirstChar { it.uppercase() }
        val modelName = Build.MODEL.orEmpty()
        val deviceModel = listOf(manufacturer, modelName).filter { it.isNotBlank() }.joinToString(" ")

        return mapOf(
            "totalRamMb" to (memInfo.totalMem / (1024L * 1024L)).toInt(),
            "availRamMb" to (memInfo.availMem / (1024L * 1024L)).toInt(),
            "appPssMb" to appPssMb,
            "lowMemory" to memInfo.lowMemory,
            "totalStorageMb" to totalStorageMb,
            "availStorageMb" to availStorageMb,
            "cpuCores" to Runtime.getRuntime().availableProcessors(),
            "cpuUsagePct" to readCpuUsagePct(),
            "batteryTempC" to batteryTempC,
            "thermalStatus" to thermalStatus,
            "deviceModel" to deviceModel.ifBlank { "Android device" },
            "androidRelease" to (Build.VERSION.RELEASE ?: ""),
            "sdkInt" to Build.VERSION.SDK_INT,
            "primaryAbi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "unknown")
        )
    }

    override fun onDestroy() {
        viewportPlugin?.onHostDestroy()
        videoExporter?.shutdown()
        super.onDestroy()
    }
}
