package app.lokara.studio.device

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Facts about the device for the report. Nothing that identifies a person. */
class DeviceChannel(messenger: BinaryMessenger, private val context: Context) {
    private val channel = MethodChannel(messenger, "app.lokara.studio/device")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "read") result.success(read()) else result.notImplemented()
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)

    private fun read(): Map<String, Any> {
        val memory = ActivityManager.MemoryInfo()
        context.getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        return mapOf(
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "android" to "${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
            "memoryMb" to (memory.totalMem / (1024 * 1024)).toInt(),
            "cores" to Runtime.getRuntime().availableProcessors(),
            "processor" to processor(),
            "heat" to context.getSystemService(PowerManager::class.java).currentThermalStatus,
        )
    }

    private fun processor(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            "${Build.SOC_MANUFACTURER} ${Build.SOC_MODEL}"
        } else {
            Build.HARDWARE
        }
}
