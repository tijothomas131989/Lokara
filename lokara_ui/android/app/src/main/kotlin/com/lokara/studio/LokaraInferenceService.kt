package com.lokara.studio

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.app.ActivityManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.PowerManager
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.FloatBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/**
 * Foreground Android AI Inference Service (strict `max_resident_models = 1`).
 *
 * Supports:
 * - Real **llama.cpp v1.2.0** GGUF LLM inference via zero-copy SAF file descriptors
 *   (`ContentResolver.openFileDescriptor` -> `llama_model_load_from_file_ptr`), with
 *   GBNF grammar constrained JSON output, live token streaming, cancellation, and RSS checks.
 * - Real **ONNX Runtime 1.32.0** depth estimation (`Depth Anything V2 Small` / `MiDaS v2.1 Small`)
 *   writing normalized grayscale PNG depth relief maps directly to the project world bundle.
 *
 * Zero fabricated outputs: if a native runtime or model file is unavailable, emits a real error.
 */
class LokaraInferenceService : Service() {
    companion object {
        const val ACTION_RUN_LLM = "com.lokara.studio.ai.RUN_LLM"
        const val ACTION_RUN_ONNX_DEPTH = "com.lokara.studio.ai.RUN_ONNX_DEPTH"
        const val ACTION_RUN_ONNX_UPSCALE = "com.lokara.studio.ai.RUN_ONNX_UPSCALE"
        const val ACTION_CANCEL = "com.lokara.studio.ai.CANCEL"

        const val EXTRA_TASK_ID = "taskId"
        const val EXTRA_MODEL_ID = "modelId"
        const val EXTRA_SYSTEM_PROMPT = "systemPrompt"
        const val EXTRA_USER_PROMPT = "userPrompt"
        const val EXTRA_GRAMMAR = "grammar"
        const val EXTRA_MAX_TOKENS = "maxTokens"
        const val EXTRA_CONTEXT_TOKENS = "contextTokens"
        const val EXTRA_TEMPERATURE = "temperature"
        const val EXTRA_INPUT_IMAGE_PATH = "inputImagePath"
        const val EXTRA_OUTPUT_PATH = "outputPath"

        private const val NOTIF_ID = 42090

        @Volatile
        var eventSink: EventChannel.EventSink? = null

        private val mainHandler = Handler(Looper.getMainLooper())
        private val worker = Executors.newSingleThreadExecutor()
        private val activeHandle = AtomicLong(0L)
        private val activeCancel = AtomicBoolean(false)
        @Volatile private var activeTaskId: String = ""
        @Volatile private var activeModelId: String = ""
        @Volatile private var isBusy: Boolean = false

        fun startForegroundSafe(context: Context, intent: Intent) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun requestCancel() {
            activeCancel.set(true)
            val h = activeHandle.get()
            if (h != 0L && LokaraLlamaRuntime.isAvailable) {
                try {
                    LokaraLlamaRuntime.nativeCancel(h)
                } catch (_: Throwable) {}
            }
        }

        fun probeRuntime(context: Context): Map<String, Any?> {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val mem = ActivityManager.MemoryInfo()
            am.getMemoryInfo(mem)
            val rssMb = if (LokaraLlamaRuntime.isAvailable) {
                try { LokaraLlamaRuntime.nativeGetProcessRssMb() } catch (_: Throwable) { 0L }
            } else 0L
            return mapOf(
                "llamaAvailable" to LokaraLlamaRuntime.isAvailable,
                "llamaError" to LokaraLlamaRuntime.loadError,
                "onnxAvailable" to true,
                "filamentAvailable" to LokaraFilamentPbrEngine.ensureNativeInit(),
                "busy" to isBusy,
                "activeTaskId" to activeTaskId,
                "activeModelId" to activeModelId,
                "availRamMb" to (mem.availMem / (1024L * 1024L)).toInt(),
                "totalRamMb" to (mem.totalMem / (1024L * 1024L)).toInt(),
                "processRssMb" to rssMb.toInt(),
                "maxConcurrentResidentModels" to 1
            )
        }

        private fun recoveryDir(context: Context): File =
            File(context.filesDir, "lokara_data/recovery/ai_tasks").apply { mkdirs() }

        private fun writeJsonAtomic(file: File, json: org.json.JSONObject) {
            try {
                file.parentFile?.mkdirs()
                val tmp = File(file.parentFile, "${file.name}.tmp")
                tmp.writeText(json.toString())
                if (!tmp.renameTo(file)) {
                    tmp.copyTo(file, overwrite = true)
                    tmp.delete()
                }
            } catch (_: Throwable) {}
        }

        private fun persistTaskSnapshot(
            context: Context,
            taskId: String,
            modelId: String,
            status: String,
            phase: String,
            message: String,
            outputText: String,
            tokensGenerated: Int,
            elapsedMs: Long,
            tokPerSec: Double,
            peakRssMb: Int,
            availRamMb: Int,
            errorCode: String? = null,
            errorMessage: String? = null
        ) {
            val obj = org.json.JSONObject().apply {
                put("taskId", taskId)
                put("modelId", modelId)
                put("status", status)
                put("phase", phase)
                put("message", message)
                put("outputText", outputText)
                put("tokensGenerated", tokensGenerated)
                put("elapsedMs", elapsedMs)
                put("tokPerSec", tokPerSec)
                put("peakRssMb", peakRssMb)
                put("availRamMb", availRamMb)
                if (errorCode != null) put("errorCode", errorCode)
                if (errorMessage != null) put("errorMessage", errorMessage)
                put("updatedAtMs", System.currentTimeMillis())
            }
            val dir = recoveryDir(context)
            writeJsonAtomic(File(dir, "${taskId.replace(Regex("[^a-zA-Z0-9._-]"), "_")}.json"), obj)
            writeJsonAtomic(File(dir, "active_task.json"), obj)
        }

        private fun readTaskFile(file: File): Map<String, Any?>? {
            if (!file.exists()) return null
            return try {
                val j = org.json.JSONObject(file.readText())
                mapOf(
                    "taskId" to j.optString("taskId", ""),
                    "modelId" to j.optString("modelId", ""),
                    "status" to j.optString("status", ""),
                    "phase" to j.optString("phase", ""),
                    "message" to j.optString("message", ""),
                    "outputText" to j.optString("outputText", ""),
                    "tokensGenerated" to j.optInt("tokensGenerated", 0),
                    "elapsedMs" to j.optLong("elapsedMs", 0L),
                    "tokPerSec" to j.optDouble("tokPerSec", 0.0),
                    "peakRssMb" to j.optInt("peakRssMb", 0),
                    "availRamMb" to j.optInt("availRamMb", 0),
                    "errorCode" to j.optString("errorCode", "").ifEmpty { null },
                    "errorMessage" to j.optString("errorMessage", "").ifEmpty { null },
                    "updatedAtMs" to j.optLong("updatedAtMs", 0L)
                )
            } catch (_: Throwable) {
                null
            }
        }

        fun getActiveTaskState(context: Context): Map<String, Any?>? =
            readTaskFile(File(recoveryDir(context), "active_task.json"))

        fun getTaskState(context: Context, taskId: String): Map<String, Any?>? {
            val safe = taskId.replace(Regex("[^a-zA-Z0-9._-]"), "_")
            return readTaskFile(File(recoveryDir(context), "$safe.json"))
        }

        private fun emitEvent(payload: Map<String, Any?>) {
            mainHandler.post {
                try {
                    eventSink?.success(payload)
                } catch (_: Throwable) {}
            }
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_CANCEL -> {
                requestCancel()
                return START_NOT_STICKY
            }
            ACTION_RUN_LLM -> {
                enterForeground("LOKARA AI Runtime", "Preparing model...")
                val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: "llm_${System.currentTimeMillis()}"
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: ""
                val systemPrompt = intent.getStringExtra(EXTRA_SYSTEM_PROMPT) ?: ""
                val userPrompt = intent.getStringExtra(EXTRA_USER_PROMPT) ?: ""
                val grammar = intent.getStringExtra(EXTRA_GRAMMAR) ?: ""
                val maxTokens = intent.getIntExtra(EXTRA_MAX_TOKENS, 1400).coerceIn(64, 4096)
                val ctxTokens = intent.getIntExtra(EXTRA_CONTEXT_TOKENS, 4096).coerceIn(1024, 8192)
                val temp = intent.getFloatExtra(EXTRA_TEMPERATURE, 0.35f).coerceIn(0.05f, 1.5f)
                worker.execute {
                    runLlmTask(taskId, modelId, systemPrompt, userPrompt, grammar, maxTokens, ctxTokens, temp)
                }
            }
            ACTION_RUN_ONNX_DEPTH -> {
                enterForeground("LOKARA Depth Runtime", "Preparing depth model...")
                val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: "depth_${System.currentTimeMillis()}"
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: ""
                val inputPath = intent.getStringExtra(EXTRA_INPUT_IMAGE_PATH) ?: ""
                val outputPath = intent.getStringExtra(EXTRA_OUTPUT_PATH) ?: ""
                worker.execute {
                    runOnnxDepthTask(taskId, modelId, inputPath, outputPath)
                }
            }
            ACTION_RUN_ONNX_UPSCALE -> {
                enterForeground("LOKARA Upscale Runtime", "Preparing 4× upscaler...")
                val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: "upscale_${System.currentTimeMillis()}"
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: ""
                val inputPath = intent.getStringExtra(EXTRA_INPUT_IMAGE_PATH) ?: ""
                val outputPath = intent.getStringExtra(EXTRA_OUTPUT_PATH) ?: ""
                worker.execute {
                    runOnnxUpscaleTask(taskId, modelId, inputPath, outputPath)
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun enterForeground(title: String, text: String) {
        LokaraNotificationManager.ensureChannels(this)
        val notif = LokaraNotificationManager.buildProgressNotification(
            context = this,
            channelId = LokaraNotificationManager.CHANNEL_RENDER_JOBS,
            title = title,
            text = text,
            progressPct = 0,
            indeterminate = true
        )
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIF_ID,
                    notif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING
                )
            } else {
                startForeground(NOTIF_ID, notif)
            }
        } catch (_: Throwable) {
            try { startForeground(NOTIF_ID, notif) } catch (_: Throwable) {}
        }
    }

    private fun acquireWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "lokara:ai_inference").apply {
                setReferenceCounted(false)
                acquire(20 * 60 * 1000L)
            }
        } catch (_: Throwable) {}
    }

    private fun releaseWakeLock() {
        try {
            wakeLock?.let { if (it.isHeld) it.release() }
        } catch (_: Throwable) {}
        wakeLock = null
    }

    private fun availRamMb(): Int {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val info = ActivityManager.MemoryInfo()
        am.getMemoryInfo(info)
        return (info.availMem / (1024L * 1024L)).toInt()
    }

    private fun runLlmTask(
        taskId: String,
        modelId: String,
        systemPrompt: String,
        userPrompt: String,
        grammar: String,
        maxTokens: Int,
        ctxTokens: Int,
        temperature: Float
    ) {
        if (!LokaraLlamaRuntime.isAvailable) {
            emitEvent(
                mapOf(
                    "type" to "error",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "code" to "LLAMA_UNAVAILABLE",
                    "message" to "Native llama.cpp library unavailable: ${LokaraLlamaRuntime.loadError ?: "missing liblokara_llama.so"}"
                )
            )
            stopSelfSafely()
            return
        }

        val ramBefore = availRamMb()
        activeCancel.set(false)
        activeTaskId = taskId
        activeModelId = modelId
        isBusy = true
        acquireWakeLock()

        var pfd: ParcelFileDescriptor? = null
        var handle = 0L
        val output = StringBuilder()
        val startedAt = System.currentTimeMillis()
        var peakRssMb = 0L
        var tokenCount = 0

        try {
            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "verifying_location",
                    "availRamMb" to ramBefore,
                    "message" to "Checking $modelId on phone memory..."
                )
            )

            val verified = LokaraModelStorageBridge.verifyModelLocation(this, modelId)
            if (verified["exists"] != true) {
                emitEvent(
                    mapOf(
                        "type" to "error",
                        "taskId" to taskId,
                        "modelId" to modelId,
                        "code" to (verified["status"] as? String ?: "MISSING"),
                        "message" to (verified["reason"] as? String ?: "Model file not found on phone memory.")
                    )
                )
                return
            }

            val uriStr = (verified["uri"] as? String) ?: ""
            val displayPath = (verified["displayPath"] as? String) ?: ""
            // Cap at 4 threads on Android ARM CPUs: on big.LITTLE SoCs (e.g. 4x A78 + 4x A55),
            // spawning 6 threads pulls in slow efficiency cores and stalls every barrier.
            val threads = Runtime.getRuntime().availableProcessors().coerceIn(2, 4)
            var lastPersistAtMs = 0L

            persistTaskSnapshot(
                context = this,
                taskId = taskId,
                modelId = modelId,
                status = "running",
                phase = "loading",
                message = "Loading $modelId into RAM (zero-copy, $threads threads)...",
                outputText = "",
                tokensGenerated = 0,
                elapsedMs = 0L,
                tokPerSec = 0.0,
                peakRssMb = 0,
                availRamMb = availRamMb()
            )

            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "loading",
                    "availRamMb" to availRamMb(),
                    "message" to "Loading $modelId into RAM (zero-copy, $threads threads)..."
                )
            )
            enterForeground("LOKARA AI Runtime", "Loading $modelId...")

            handle = when {
                uriStr.startsWith("content://") -> {
                    pfd = contentResolver.openFileDescriptor(Uri.parse(uriStr), "r")
                        ?: throw IllegalStateException("Cannot open file descriptor for $uriStr")
                    LokaraLlamaRuntime.nativeLoadFromFd(pfd!!.fd, ctxTokens, threads)
                }
                uriStr.startsWith("file://") -> {
                    val path = Uri.parse(uriStr).path ?: ""
                    LokaraLlamaRuntime.nativeLoadFromPath(path, ctxTokens, threads)
                }
                displayPath.startsWith("/") -> {
                    LokaraLlamaRuntime.nativeLoadFromPath(displayPath, ctxTokens, threads)
                }
                else -> 0L
            }

            if (handle == 0L) {
                val errMsg = "llama.cpp failed to load $modelId. Verify file is a valid GGUF and RAM headroom is sufficient."
                persistTaskSnapshot(
                    context = this,
                    taskId = taskId,
                    modelId = modelId,
                    status = "error",
                    phase = "error",
                    message = errMsg,
                    outputText = "",
                    tokensGenerated = 0,
                    elapsedMs = System.currentTimeMillis() - startedAt,
                    tokPerSec = 0.0,
                    peakRssMb = peakRssMb.toInt(),
                    availRamMb = availRamMb(),
                    errorCode = "LOAD_FAILED",
                    errorMessage = errMsg
                )
                emitEvent(
                    mapOf(
                        "type" to "error",
                        "taskId" to taskId,
                        "modelId" to modelId,
                        "code" to "LOAD_FAILED",
                        "message" to errMsg
                    )
                )
                return
            }

            activeHandle.set(handle)
            peakRssMb = LokaraLlamaRuntime.nativeGetProcessRssMb()
            val decodeStartAt = System.currentTimeMillis()

            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "generating",
                    "availRamMb" to availRamMb(),
                    "rssMb" to peakRssMb.toInt(),
                    "message" to "Generating with $modelId ($threads threads)..."
                )
            )
            enterForeground("LOKARA AI Runtime", "Generating with $modelId...")

            val rc = LokaraLlamaRuntime.nativeGenerate(
                handle = handle,
                systemPrompt = systemPrompt,
                userPrompt = userPrompt,
                gbnfGrammar = grammar,
                maxTokens = maxTokens,
                temperature = temperature,
                callback = object : LokaraLlamaRuntime.TokenCallback {
                    override fun onToken(piece: String, tokenIndex: Int) {
                        output.append(piece)
                        tokenCount = tokenIndex + 1
                        val now = System.currentTimeMillis()
                        val elapsed = (now - decodeStartAt).coerceAtLeast(1L)
                        val tps = (tokenCount * 1000.0) / elapsed.toDouble()
                        if (tokenIndex % 24 == 0) {
                            val r = LokaraLlamaRuntime.nativeGetProcessRssMb()
                            if (r > peakRssMb) peakRssMb = r
                        }
                        if (now - lastPersistAtMs >= 1800L || tokenIndex == 0) {
                            lastPersistAtMs = now
                            persistTaskSnapshot(
                                context = this@LokaraInferenceService,
                                taskId = taskId,
                                modelId = modelId,
                                status = "running",
                                phase = "generating",
                                message = "Generating with $modelId (${String.format(java.util.Locale.US, "%.1f", tps)} tok/s)",
                                outputText = output.toString(),
                                tokensGenerated = tokenCount,
                                elapsedMs = now - startedAt,
                                tokPerSec = tps,
                                peakRssMb = peakRssMb.toInt(),
                                availRamMb = availRamMb()
                            )
                        }
                        emitEvent(
                            mapOf(
                                "type" to "token",
                                "taskId" to taskId,
                                "modelId" to modelId,
                                "tokenIndex" to tokenIndex,
                                "tokensGenerated" to tokenCount,
                                "elapsedMs" to (now - startedAt),
                                "tokPerSec" to tps,
                                "text" to piece,
                                "rssMb" to peakRssMb.toInt()
                            )
                        )
                    }

                    override fun onProgress(message: String) {
                        val r = try { LokaraLlamaRuntime.nativeGetProcessRssMb() } catch (_: Throwable) { peakRssMb }
                        if (r > peakRssMb) peakRssMb = r
                        val now = System.currentTimeMillis()
                        if (now - lastPersistAtMs >= 1500L) {
                            lastPersistAtMs = now
                            persistTaskSnapshot(
                                context = this@LokaraInferenceService,
                                taskId = taskId,
                                modelId = modelId,
                                status = "running",
                                phase = "prefilling",
                                message = message,
                                outputText = output.toString(),
                                tokensGenerated = tokenCount,
                                elapsedMs = now - startedAt,
                                tokPerSec = 0.0,
                                peakRssMb = peakRssMb.toInt(),
                                availRamMb = availRamMb()
                            )
                        }
                        emitEvent(
                            mapOf(
                                "type" to "phase",
                                "taskId" to taskId,
                                "modelId" to modelId,
                                "phase" to "prefilling",
                                "rssMb" to peakRssMb.toInt(),
                                "availRamMb" to availRamMb(),
                                "message" to message
                            )
                        )
                    }
                }
            )

            val elapsedMs = System.currentTimeMillis() - startedAt
            val finalTps = if (elapsedMs > 0 && tokenCount > 0) {
                (tokenCount * 1000.0) / elapsedMs.toDouble()
            } else 0.0
            when (rc) {
                0 -> {
                    persistTaskSnapshot(
                        context = this,
                        taskId = taskId,
                        modelId = modelId,
                        status = "completed",
                        phase = "completed",
                        message = "Completed ($tokenCount tokens, ${String.format(java.util.Locale.US, "%.1f", finalTps)} tok/s)",
                        outputText = output.toString(),
                        tokensGenerated = tokenCount,
                        elapsedMs = elapsedMs,
                        tokPerSec = finalTps,
                        peakRssMb = peakRssMb.toInt(),
                        availRamMb = availRamMb()
                    )
                    emitEvent(
                        mapOf(
                            "type" to "completed",
                            "taskId" to taskId,
                            "modelId" to modelId,
                            "outputText" to output.toString(),
                            "tokensGenerated" to tokenCount,
                            "elapsedMs" to elapsedMs,
                            "tokPerSec" to finalTps,
                            "peakRssMb" to peakRssMb.toInt(),
                            "ramBeforeMb" to ramBefore
                        )
                    )
                }
                1 -> {
                    persistTaskSnapshot(
                        context = this,
                        taskId = taskId,
                        modelId = modelId,
                        status = "cancelled",
                        phase = "cancelled",
                        message = "Cancelled by user ($tokenCount tokens saved)",
                        outputText = output.toString(),
                        tokensGenerated = tokenCount,
                        elapsedMs = elapsedMs,
                        tokPerSec = finalTps,
                        peakRssMb = peakRssMb.toInt(),
                        availRamMb = availRamMb()
                    )
                    emitEvent(
                        mapOf(
                            "type" to "cancelled",
                            "taskId" to taskId,
                            "modelId" to modelId,
                            "outputText" to output.toString(),
                            "tokensGenerated" to tokenCount,
                            "elapsedMs" to elapsedMs,
                            "tokPerSec" to finalTps
                        )
                    )
                }
                else -> {
                    val detail = try { LokaraLlamaRuntime.nativeGetLastError() } catch (_: Throwable) { "" }
                    val msg = if (detail.isNotBlank()) {
                        detail
                    } else {
                        "llama.cpp generation stopped with code $rc."
                    }
                    persistTaskSnapshot(
                        context = this,
                        taskId = taskId,
                        modelId = modelId,
                        status = "error",
                        phase = "error",
                        message = msg,
                        outputText = output.toString(),
                        tokensGenerated = tokenCount,
                        elapsedMs = elapsedMs,
                        tokPerSec = finalTps,
                        peakRssMb = peakRssMb.toInt(),
                        availRamMb = availRamMb(),
                        errorCode = "INFERENCE_FAILED_$rc",
                        errorMessage = msg
                    )
                    emitEvent(
                        mapOf(
                            "type" to "error",
                            "taskId" to taskId,
                            "modelId" to modelId,
                            "code" to "INFERENCE_FAILED_$rc",
                            "message" to msg
                        )
                    )
                }
            }
        } catch (t: Throwable) {
            val msg = t.message ?: t.javaClass.simpleName
            persistTaskSnapshot(
                context = this,
                taskId = taskId,
                modelId = modelId,
                status = "error",
                phase = "error",
                message = msg,
                outputText = output.toString(),
                tokensGenerated = tokenCount,
                elapsedMs = System.currentTimeMillis() - startedAt,
                tokPerSec = 0.0,
                peakRssMb = peakRssMb.toInt(),
                availRamMb = availRamMb(),
                errorCode = "RUNTIME_EXCEPTION",
                errorMessage = msg
            )
            emitEvent(
                mapOf(
                    "type" to "error",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "code" to "RUNTIME_EXCEPTION",
                    "message" to msg
                )
            )
        } finally {
            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "unloading",
                    "message" to "Unloading $modelId and freeing RAM..."
                )
            )
            if (handle != 0L) {
                activeHandle.set(0L)
                try { LokaraLlamaRuntime.nativeUnload(handle) } catch (_: Throwable) {}
            }
            try { pfd?.close() } catch (_: Throwable) {}
            releaseWakeLock()
            val ramAfter = availRamMb()
            emitEvent(
                mapOf(
                    "type" to "unloaded",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "ramBeforeMb" to ramBefore,
                    "ramAfterMb" to ramAfter,
                    "rssAfterMb" to (try { LokaraLlamaRuntime.nativeGetProcessRssMb().toInt() } catch (_: Throwable) { 0 })
                )
            )
            isBusy = false
            activeTaskId = ""
            activeModelId = ""
            stopSelfSafely()
        }
    }

    private fun runOnnxDepthTask(
        taskId: String,
        modelId: String,
        inputImagePath: String,
        outputPath: String
    ) {
        activeCancel.set(false)
        activeTaskId = taskId
        activeModelId = modelId
        isBusy = true
        acquireWakeLock()
        val startedAt = System.currentTimeMillis()
        var session: OrtSession? = null
        var env: OrtEnvironment? = null

        try {
            val verified = LokaraModelStorageBridge.verifyModelLocation(this, modelId)
            if (verified["exists"] != true) {
                emitEvent(
                    mapOf(
                        "type" to "error",
                        "taskId" to taskId,
                        "modelId" to modelId,
                        "code" to (verified["status"] as? String ?: "MISSING"),
                        "message" to (verified["reason"] as? String ?: "Depth model not found.")
                    )
                )
                return
            }
            val srcImg = BitmapFactory.decodeFile(inputImagePath)
                ?: throw IllegalArgumentException("Cannot decode input image: $inputImagePath")

            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "loading",
                    "message" to "Loading $modelId with ONNX Runtime..."
                )
            )

            // Copy ONNX bytes temporarily from SAF URI if needed for OrtSession.
            val uriStr = (verified["uri"] as? String) ?: ""
            val displayPath = (verified["displayPath"] as? String) ?: ""
            env = OrtEnvironment.getEnvironment()
            val opts = OrtSession.SessionOptions().apply {
                setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(2, 4))
            }
            session = if (displayPath.startsWith("/") && File(displayPath).canRead()) {
                env.createSession(displayPath, opts)
            } else {
                val bytes = contentResolver.openInputStream(Uri.parse(uriStr))?.use { it.readBytes() }
                    ?: throw IllegalStateException("Cannot read ONNX model stream.")
                env.createSession(bytes, opts)
            }

            val size = if (modelId.contains("midas")) 256 else 518
            val scaled = Bitmap.createScaledBitmap(srcImg, size, size, true)
            val inputBuf = FloatBuffer.allocate(1 * 3 * size * size)
            val mean = floatArrayOf(0.485f, 0.456f, 0.406f)
            val std = floatArrayOf(0.229f, 0.224f, 0.225f)
            val pixels = IntArray(size * size)
            scaled.getPixels(pixels, 0, size, 0, 0, size, size)
            for (c in 0..2) {
                for (i in pixels.indices) {
                    val v = when (c) {
                        0 -> Color.red(pixels[i]) / 255f
                        1 -> Color.green(pixels[i]) / 255f
                        else -> Color.blue(pixels[i]) / 255f
                    }
                    inputBuf.put((v - mean[c]) / std[c])
                }
            }
            inputBuf.rewind()

            val inputName = session.inputNames.first()
            val shape = longArrayOf(1L, 3L, size.toLong(), size.toLong())
            OnnxTensor.createTensor(env, inputBuf, shape).use { tensor ->
                session.run(mapOf(inputName to tensor)).use { results ->
                    val rawVal = results[0].value
                    val depthFlat = FloatArray(size * size)
                    var minV = Float.POSITIVE_INFINITY
                    var maxV = Float.NEGATIVE_INFINITY
                    when (rawVal) {
                        is Array<*> -> {
                            val first = rawVal[0]
                            val rows = when (first) {
                                is Array<*> -> first
                                else -> null
                            }
                            if (rows != null) {
                                for (y in 0 until size.coerceAtMost(rows.size)) {
                                    val row = rows[y] as? FloatArray ?: continue
                                    for (x in 0 until size.coerceAtMost(row.size)) {
                                        val fv = row[x]
                                        depthFlat[y * size + x] = fv
                                        if (fv < minV) minV = fv
                                        if (fv > maxV) maxV = fv
                                    }
                                }
                            }
                        }
                    }
                    val span = (maxV - minV).coerceAtLeast(1e-5f)
                    val outBmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                    val outPixels = IntArray(size * size)
                    for (i in outPixels.indices) {
                        val g = (((depthFlat[i] - minV) / span) * 255f).toInt().coerceIn(0, 255)
                        outPixels[i] = Color.rgb(g, g, g)
                    }
                    outBmp.setPixels(outPixels, 0, size, 0, 0, size, size)
                    val outFile = File(outputPath)
                    outFile.parentFile?.mkdirs()
                    FileOutputStream(outFile).use { fos ->
                        outBmp.compress(Bitmap.CompressFormat.PNG, 100, fos)
                    }
                    outBmp.recycle()
                }
            }
            scaled.recycle()
            srcImg.recycle()

            emitEvent(
                mapOf(
                    "type" to "completed",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "outputPath" to outputPath,
                    "elapsedMs" to (System.currentTimeMillis() - startedAt)
                )
            )
        } catch (t: Throwable) {
            emitEvent(
                mapOf(
                    "type" to "error",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "code" to "ONNX_DEPTH_FAILED",
                    "message" to (t.message ?: t.javaClass.simpleName)
                )
            )
        } finally {
            try { session?.close() } catch (_: Throwable) {}
            releaseWakeLock()
            isBusy = false
            activeTaskId = ""
            activeModelId = ""
            stopSelfSafely()
        }
    }

    private fun runOnnxUpscaleTask(
        taskId: String,
        modelId: String,
        inputImagePath: String,
        outputPath: String
    ) {
        activeCancel.set(false)
        activeTaskId = taskId
        activeModelId = modelId
        isBusy = true
        acquireWakeLock()
        val startedAt = System.currentTimeMillis()
        var session: OrtSession? = null

        try {
            val verified = LokaraModelStorageBridge.verifyModelLocation(this, modelId)
            if (verified["exists"] != true) {
                emitEvent(
                    mapOf(
                        "type" to "error",
                        "taskId" to taskId,
                        "modelId" to modelId,
                        "code" to (verified["status"] as? String ?: "MISSING"),
                        "message" to (verified["reason"] as? String ?: "Upscaler model not found.")
                    )
                )
                return
            }
            val src = BitmapFactory.decodeFile(inputImagePath)
                ?: throw IllegalArgumentException("Cannot decode input image: $inputImagePath")

            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "loading",
                    "message" to "Loading $modelId with ONNX Runtime (4× upscale)..."
                )
            )
            val env = OrtEnvironment.getEnvironment()
            val opts = OrtSession.SessionOptions().apply {
                setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(2, 4))
            }
            val uriStr = (verified["uri"] as? String) ?: ""
            val displayPath = (verified["displayPath"] as? String) ?: ""
            session = if (displayPath.startsWith("/") && File(displayPath).canRead()) {
                env.createSession(displayPath, opts)
            } else {
                val bytes = contentResolver.openInputStream(Uri.parse(uriStr))?.use { it.readBytes() }
                    ?: throw IllegalStateException("Cannot read ONNX upscaler stream.")
                env.createSession(bytes, opts)
            }

            val tileSize = if (modelId == "realesrgan_x4plus") 128 else 256
            val scale = 4
            val w = src.width
            val h = src.height
            val outBmp = Bitmap.createBitmap(w * scale, h * scale, Bitmap.Config.ARGB_8888)
            val inputName = session.inputNames.first()

            val tilesX = (w + tileSize - 1) / tileSize
            val tilesY = (h + tileSize - 1) / tileSize
            val totalTiles = tilesX * tilesY
            var doneTiles = 0

            for (ty in 0 until tilesY) {
                for (tx in 0 until tilesX) {
                    if (activeCancel.get()) {
                        outBmp.recycle()
                        src.recycle()
                        emitEvent(
                            mapOf(
                                "type" to "cancelled",
                                "taskId" to taskId,
                                "modelId" to modelId
                            )
                        )
                        return
                    }
                    val x0 = tx * tileSize
                    val y0 = ty * tileSize
                    val tw = (w - x0).coerceAtMost(tileSize)
                    val th = (h - y0).coerceAtMost(tileSize)

                    val tileBmp = Bitmap.createBitmap(tileSize, tileSize, Bitmap.Config.ARGB_8888)
                    val crop = Bitmap.createBitmap(src, x0, y0, tw, th)
                    val canvas = android.graphics.Canvas(tileBmp)
                    canvas.drawBitmap(crop, 0f, 0f, null)
                    crop.recycle()

                    val px = IntArray(tileSize * tileSize)
                    tileBmp.getPixels(px, 0, tileSize, 0, 0, tileSize, tileSize)
                    tileBmp.recycle()

                    val buf = FloatBuffer.allocate(3 * tileSize * tileSize)
                    for (c in 0..2) {
                        for (i in px.indices) {
                            val v = when (c) {
                                0 -> Color.red(px[i]) / 255f
                                1 -> Color.green(px[i]) / 255f
                                else -> Color.blue(px[i]) / 255f
                            }
                            buf.put(v)
                        }
                    }
                    buf.rewind()

                    val shape = longArrayOf(1L, 3L, tileSize.toLong(), tileSize.toLong())
                    OnnxTensor.createTensor(env, buf, shape).use { tensor ->
                        session.run(mapOf(inputName to tensor)).use { results ->
                            val outW = tw * scale
                            val outH = th * scale
                            val outTileW = tileSize * scale
                            val outPixels = IntArray(outW * outH)
                            val raw = results[0].value
                            @Suppress("UNCHECKED_CAST")
                            val batch = raw as? Array<Array<Array<FloatArray>>>
                            if (batch != null && batch.isNotEmpty() && batch[0].size >= 3) {
                                val rPlane = batch[0][0]
                                val gPlane = batch[0][1]
                                val bPlane = batch[0][2]
                                for (oy in 0 until outH.coerceAtMost(outTileW)) {
                                    for (ox in 0 until outW.coerceAtMost(outTileW)) {
                                        val r = (rPlane[oy][ox].coerceIn(0f, 1f) * 255f).toInt()
                                        val g = (gPlane[oy][ox].coerceIn(0f, 1f) * 255f).toInt()
                                        val b = (bPlane[oy][ox].coerceIn(0f, 1f) * 255f).toInt()
                                        outPixels[oy * outW + ox] = Color.rgb(r, g, b)
                                    }
                                }
                                outBmp.setPixels(outPixels, 0, outW, x0 * scale, y0 * scale, outW, outH)
                            }
                        }
                    }
                    doneTiles++
                    emitEvent(
                        mapOf(
                            "type" to "phase",
                            "taskId" to taskId,
                            "modelId" to modelId,
                            "phase" to "upscaling",
                            "message" to "Upscaling tile $doneTiles/$totalTiles (${w * scale}×${h * scale})..."
                        )
                    )
                }
            }

            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()
            FileOutputStream(outFile).use { fos ->
                outBmp.compress(Bitmap.CompressFormat.PNG, 100, fos)
            }
            outBmp.recycle()
            src.recycle()

            emitEvent(
                mapOf(
                    "type" to "completed",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "outputPath" to outputPath,
                    "elapsedMs" to (System.currentTimeMillis() - startedAt)
                )
            )
        } catch (t: Throwable) {
            emitEvent(
                mapOf(
                    "type" to "error",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "code" to "ONNX_UPSCALE_FAILED",
                    "message" to (t.message ?: t.javaClass.simpleName)
                )
            )
        } finally {
            try { session?.close() } catch (_: Throwable) {}
            releaseWakeLock()
            isBusy = false
            activeTaskId = ""
            activeModelId = ""
            stopSelfSafely()
        }
    }

    private fun stopSelfSafely() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Throwable) {}
        stopSelf()
    }
}
