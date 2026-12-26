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
        const val ACTION_RUN_MNN_DIFFUSION = "com.lokara.studio.ai.RUN_MNN_DIFFUSION"
        const val ACTION_BEGIN_PIPELINE_SESSION = "com.lokara.studio.ai.BEGIN_PIPELINE_SESSION"
        const val ACTION_END_PIPELINE_SESSION = "com.lokara.studio.ai.END_PIPELINE_SESSION"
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
        const val EXTRA_STEPS = "steps"
        const val EXTRA_PIPELINE_LABEL = "pipelineLabel"

        private const val NOTIF_ID = 42090

        @Volatile
        var eventSink: EventChannel.EventSink? = null

        private val mainHandler = Handler(Looper.getMainLooper())
        private val worker = Executors.newSingleThreadExecutor()
        private val activeHandle = AtomicLong(0L)
        private val activeCancel = AtomicBoolean(false)
        private val pipelineSessionActive = AtomicBoolean(false)
        @Volatile private var activeInstance: LokaraInferenceService? = null
        @Volatile private var activeTaskId: String = ""
        @Volatile private var activeModelId: String = ""
        @Volatile private var isBusy: Boolean = false

        fun startForegroundSafe(context: Context, intent: Intent) {
            // When a sequential multi-model pipeline session already holds the live
            // foreground service, dispatch directly onto it instead of calling
            // startForegroundService() again (which Android 12+ rejects when the
            // user locks the screen or switches apps between steps).
            val live = activeInstance
            if (live != null && (pipelineSessionActive.get() || isBusy)) {
                mainHandler.post { live.handleActionIntent(intent) }
                return
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (t: Throwable) {
                val retryLive = activeInstance
                if (retryLive != null) {
                    mainHandler.post { retryLive.handleActionIntent(intent) }
                    return
                }
                throw t
            }
        }

        fun endPipelineSession() {
            pipelineSessionActive.set(false)
            val live = activeInstance
            if (live != null && !isBusy) {
                mainHandler.post { live.stopSelfSafely(force = true) }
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
            val mnnOk = LokaraMnnRuntime.ensureProbed()
            return mapOf(
                "llamaAvailable" to LokaraLlamaRuntime.isAvailable,
                "llamaError" to LokaraLlamaRuntime.loadError,
                "onnxAvailable" to true,
                "mnnAvailable" to mnnOk,
                "mnnError" to LokaraMnnRuntime.loadError,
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
                val tmp = File(file.parentFile, "${file.name}.${System.nanoTime()}.tmp")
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

    override fun onCreate() {
        super.onCreate()
        activeInstance = this
    }

    override fun onDestroy() {
        if (activeInstance === this) {
            activeInstance = null
        }
        pipelineSessionActive.set(false)
        releaseWakeLock()
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        activeInstance = this
        handleActionIntent(intent)
        return START_NOT_STICKY
    }

    internal fun handleActionIntent(intent: Intent?) {
        when (intent?.action) {
            ACTION_BEGIN_PIPELINE_SESSION -> {
                pipelineSessionActive.set(true)
                val label = intent.getStringExtra(EXTRA_PIPELINE_LABEL) ?: "LOKARA 3D World Pipeline"
                enterForeground(label, "Holding sequential AI session (1 model in RAM)...")
                acquireWakeLock()
            }
            ACTION_END_PIPELINE_SESSION -> {
                pipelineSessionActive.set(false)
                if (!isBusy) {
                    stopSelfSafely(force = true)
                }
            }
            ACTION_CANCEL -> {
                pipelineSessionActive.set(false)
                requestCancel()
                if (!isBusy) {
                    stopSelfSafely(force = true)
                }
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
            ACTION_RUN_MNN_DIFFUSION -> {
                enterForeground("LOKARA Image Runtime", "Checking MNN diffusion bundle...")
                val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: "mnn_${System.currentTimeMillis()}"
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: ""
                val prompt = intent.getStringExtra(EXTRA_USER_PROMPT) ?: ""
                val outputPath = intent.getStringExtra(EXTRA_OUTPUT_PATH) ?: ""
                val steps = intent.getIntExtra(EXTRA_STEPS, 4).coerceIn(1, 30)
                worker.execute {
                    runMnnDiffusionTask(taskId, modelId, prompt, outputPath, steps)
                }
            }
        }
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
            val existing = wakeLock
            if (existing != null && existing.isHeld) return
            val timeoutMs = if (pipelineSessionActive.get()) {
                3 * 60 * 60 * 1000L
            } else {
                20 * 60 * 1000L
            }
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "lokara:ai_inference").apply {
                setReferenceCounted(false)
                acquire(timeoutMs)
            }
        } catch (_: Throwable) {}
    }

    private fun releaseWakeLock() {
        if (pipelineSessionActive.get() && activeInstance === this) return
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

    /**
     * Resolves a phone-memory ONNX model to a readable local file path without loading
     * multi-tens-of-MB bytes onto the Java heap. Stages SAF URIs in 256 KB chunks into
     * disposable `cacheDir/onnx_stage/` and returns `(path, tempFileToDelete)`.
     */
    private fun resolveOnnxLocalPath(
        uriStr: String,
        displayPath: String,
        modelId: String
    ): Pair<String, File?> {
        val extHint = displayPath.substringAfterLast('.', "onnx").lowercase()
        val inspection = LokaraModelFormatPipeline.inspect(
            context = this,
            modelId = modelId,
            declaredFormat = if (extHint == "zip") "zip" else "onnx",
            uriStr = uriStr,
            displayPath = displayPath
        )
        if (!inspection.isCompatible) {
            throw IllegalStateException(inspection.reason)
        }
        val stageDir = File(cacheDir, "onnx_stage").apply { mkdirs() }
        val safe = modelId.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        if (inspection.bundleLayout == "onnx_zip_bundle" && inspection.primaryOnnxEntry != null) {
            val staged = File(stageDir, "${safe}_${System.nanoTime()}.onnx")
            val ok = LokaraModelFormatPipeline.extractSingleZipEntry(
                context = this,
                uriStr = uriStr,
                displayPath = displayPath,
                targetEntryPath = inspection.primaryOnnxEntry,
                outFile = staged
            )
            if (!ok) {
                throw IllegalStateException("Failed to extract ${inspection.primaryOnnxEntry} from $modelId archive.")
            }
            validateOnnxHeader(staged, modelId)
            return Pair(staged.absolutePath, staged)
        }
        if (displayPath.startsWith("/") && File(displayPath).canRead()) {
            validateOnnxHeader(File(displayPath), modelId)
            return Pair(displayPath, null)
        }
        val staged = File(stageDir, "${safe}_${System.nanoTime()}.onnx")
        try {
            val input = contentResolver.openInputStream(Uri.parse(uriStr))
                ?: throw IllegalStateException("Cannot open ONNX model stream for $modelId.")
            input.use { src ->
                FileOutputStream(staged).use { dst ->
                    val buf = ByteArray(256 * 1024)
                    var read = src.read(buf)
                    while (read > 0) {
                        dst.write(buf, 0, read)
                        read = src.read(buf)
                    }
                    dst.fd.sync()
                }
            }
            validateOnnxHeader(staged, modelId)
            return Pair(staged.absolutePath, staged)
        } catch (t: Throwable) {
            try {
                staged.delete()
            } catch (_: Throwable) {}
            throw t
        }
    }

    private fun validateOnnxHeader(file: File, modelId: String) {
        val len = file.length()
        if (len < 4096L) {
            throw IllegalStateException(
                "$modelId file is truncated or empty ($len bytes). Re-download it in Model Hub."
            )
        }
        val inspection = LokaraModelFormatPipeline.inspect(
            context = this,
            modelId = modelId,
            declaredFormat = "onnx",
            uriStr = "",
            displayPath = file.absolutePath
        )
        if (!inspection.isCompatible) {
            throw IllegalStateException(inspection.reason)
        }
    }

    private fun saveBitmapAtomicPng(bmp: Bitmap, outputPath: String): File {
        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        val tmp = File(outFile.parentFile, "${outFile.name}.${System.nanoTime()}.tmp")
        FileOutputStream(tmp).use { fos ->
            bmp.compress(Bitmap.CompressFormat.PNG, 100, fos)
        }
        if (!tmp.renameTo(outFile)) {
            tmp.copyTo(outFile, overwrite = true)
            tmp.delete()
        }
        return outFile
    }

    private fun inspectSquareInputSize(session: OrtSession, fallbackSize: Int): Int {
        return try {
            val firstName = session.inputNames.firstOrNull() ?: return fallbackSize
            val info = session.inputInfo[firstName]?.info as? ai.onnxruntime.TensorInfo ?: return fallbackSize
            val shape = info.shape
            // Typical NCHW `[1, 3, H, W]`
            if (shape.size == 4 && shape[2] > 0 && shape[3] > 0) {
                return shape[2].toInt().coerceIn(64, 1024)
            }
            fallbackSize
        } catch (_: Throwable) {
            fallbackSize
        }
    }

    private fun extractDepthPlane(
        tensor: OnnxTensor,
        targetSize: Int
    ): Pair<FloatArray, Pair<Int, Int>> {
        val info = tensor.info
        val shape = info.shape
        val raw = tensor.value
        // 4D `[1, 1, H, W]`
        if (raw is Array<*> && shape.size == 4) {
            val cArr = raw.firstOrNull() as? Array<*>
            val hArr = cArr?.firstOrNull() as? Array<*>
            if (hArr != null && hArr.isNotEmpty()) {
                val h = hArr.size
                val w = (hArr[0] as? FloatArray)?.size ?: targetSize
                val out = FloatArray(h * w)
                for (y in 0 until h) {
                    val row = hArr[y] as? FloatArray ?: continue
                    for (x in 0 until w.coerceAtMost(row.size)) {
                        val fv = row[x]
                        out[y * w + x] = if (fv.isFinite()) fv else 0f
                    }
                }
                return Pair(out, Pair(w, h))
            }
        }
        // 3D `[1, H, W]`
        if (raw is Array<*> && shape.size == 3) {
            val hArr = raw.firstOrNull() as? Array<*>
            if (hArr != null && hArr.isNotEmpty()) {
                val h = hArr.size
                val w = (hArr[0] as? FloatArray)?.size ?: targetSize
                val out = FloatArray(h * w)
                for (y in 0 until h) {
                    val row = hArr[y] as? FloatArray ?: continue
                    for (x in 0 until w.coerceAtMost(row.size)) {
                        val fv = row[x]
                        out[y * w + x] = if (fv.isFinite()) fv else 0f
                    }
                }
                return Pair(out, Pair(w, h))
            }
        }
        // 2D `[H, W]`
        if (raw is Array<*> && shape.size == 2) {
            val h = raw.size
            val w = (raw[0] as? FloatArray)?.size ?: targetSize
            val out = FloatArray(h * w)
            for (y in 0 until h) {
                val row = raw[y] as? FloatArray ?: continue
                for (x in 0 until w.coerceAtMost(row.size)) {
                    val fv = row[x]
                    out[y * w + x] = if (fv.isFinite()) fv else 0f
                }
            }
            return Pair(out, Pair(w, h))
        }
        // Generic flat FloatBuffer fallback (works for ANY float32 depth tensor rank).
        val fb = tensor.floatBuffer ?: throw IllegalStateException("Depth model output is not a float tensor.")
        fb.rewind()
        val count = fb.remaining()
        if (count <= 0) throw IllegalStateException("Depth model returned an empty tensor.")
        val out = FloatArray(count) { i ->
            val v = fb.get(i)
            if (v.isFinite()) v else 0f
        }
        val side = kotlin.math.sqrt(count.toDouble()).toInt().coerceAtLeast(1)
        return Pair(out, Pair(side, (count / side).coerceAtLeast(1)))
    }

    private fun runOnnxDepthTask(
        taskId: String,
        modelId: String,
        inputImagePath: String,
        outputPath: String
    ) {
        val ramBefore = availRamMb()
        activeCancel.set(false)
        activeTaskId = taskId
        activeModelId = modelId
        isBusy = true
        acquireWakeLock()
        val startedAt = System.currentTimeMillis()
        var session: OrtSession? = null
        var stagedFile: File? = null

        try {
            val verified = LokaraModelStorageBridge.verifyModelLocation(this, modelId)
            if (verified["exists"] != true) {
                val reason = verified["reason"] as? String ?: "Depth model not found."
                val code = verified["status"] as? String ?: "MISSING"
                persistTaskSnapshot(this, taskId, modelId, "error", "error", reason, "", 0, 0L, 0.0, 0, availRamMb(), code, reason)
                emitEvent(mapOf("type" to "error", "taskId" to taskId, "modelId" to modelId, "code" to code, "message" to reason))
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
                    "availRamMb" to availRamMb(),
                    "message" to "Loading $modelId with ONNX Runtime..."
                )
            )
            persistTaskSnapshot(this, taskId, modelId, "running", "loading", "Loading $modelId...", "", 0, 0L, 0.0, 0, availRamMb())

            val uriStr = (verified["uri"] as? String) ?: ""
            val displayPath = (verified["displayPath"] as? String) ?: ""
            val (localPath, tempStaged) = resolveOnnxLocalPath(uriStr, displayPath, modelId)
            stagedFile = tempStaged

            val env = OrtEnvironment.getEnvironment()
            val opts = OrtSession.SessionOptions().apply {
                setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(2, 4))
            }
            session = env.createSession(localPath, opts)

            val defaultSize = if (modelId.contains("midas")) 256 else 518
            val size = inspectSquareInputSize(session, defaultSize)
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
                    val outTensor = results[0] as? OnnxTensor
                        ?: throw IllegalStateException("Depth output was not an ONNX tensor.")
                    val (depthFlat, dims) = extractDepthPlane(outTensor, size)
                    val outW = dims.first
                    val outH = dims.second
                    // Percentile-clamped contrast stretch (2nd..98th) so sky outliers never crush terrain relief.
                    val sorted = depthFlat.copyOf().also { it.sort() }
                    val loIdx = (sorted.size * 0.02).toInt().coerceIn(0, (sorted.size - 1).coerceAtLeast(0))
                    val hiIdx = (sorted.size * 0.98).toInt().coerceIn(loIdx, (sorted.size - 1).coerceAtLeast(0))
                    val minV = sorted[loIdx]
                    val maxV = sorted[hiIdx]
                    val span = (maxV - minV).coerceAtLeast(1e-5f)

                    val outBmp = Bitmap.createBitmap(outW, outH, Bitmap.Config.ARGB_8888)
                    val outPixels = IntArray(outW * outH)
                    for (i in outPixels.indices) {
                        val fv = if (i < depthFlat.size) depthFlat[i] else minV
                        val g = (((fv - minV) / span) * 255f).toInt().coerceIn(0, 255)
                        outPixels[i] = Color.rgb(g, g, g)
                    }
                    outBmp.setPixels(outPixels, 0, outW, 0, 0, outW, outH)
                    saveBitmapAtomicPng(outBmp, outputPath)
                    outBmp.recycle()
                }
            }
            scaled.recycle()
            srcImg.recycle()

            val elapsed = System.currentTimeMillis() - startedAt
            persistTaskSnapshot(this, taskId, modelId, "completed", "completed", "Depth map saved", outputPath, 1, elapsed, 0.0, 0, availRamMb())
            emitEvent(
                mapOf(
                    "type" to "completed",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "outputPath" to outputPath,
                    "elapsedMs" to elapsed
                )
            )
        } catch (t: Throwable) {
            val msg = t.message ?: t.javaClass.simpleName
            persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, System.currentTimeMillis() - startedAt, 0.0, 0, availRamMb(), "ONNX_DEPTH_FAILED", msg)
            emitEvent(
                mapOf(
                    "type" to "error",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "code" to "ONNX_DEPTH_FAILED",
                    "message" to msg
                )
            )
        } finally {
            try { session?.close() } catch (_: Throwable) {}
            try { stagedFile?.delete() } catch (_: Throwable) {}
            releaseWakeLock()
            val ramAfter = availRamMb()
            emitEvent(
                mapOf(
                    "type" to "unloaded",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "ramBeforeMb" to ramBefore,
                    "ramAfterMb" to ramAfter
                )
            )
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
        val ramBefore = availRamMb()
        activeCancel.set(false)
        activeTaskId = taskId
        activeModelId = modelId
        isBusy = true
        acquireWakeLock()
        val startedAt = System.currentTimeMillis()
        var session: OrtSession? = null
        var stagedFile: File? = null

        try {
            val verified = LokaraModelStorageBridge.verifyModelLocation(this, modelId)
            if (verified["exists"] != true) {
                val reason = verified["reason"] as? String ?: "Upscaler model not found."
                val code = verified["status"] as? String ?: "MISSING"
                persistTaskSnapshot(this, taskId, modelId, "error", "error", reason, "", 0, 0L, 0.0, 0, availRamMb(), code, reason)
                emitEvent(mapOf("type" to "error", "taskId" to taskId, "modelId" to modelId, "code" to code, "message" to reason))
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
                    "availRamMb" to availRamMb(),
                    "message" to "Loading $modelId with ONNX Runtime (4× upscale)..."
                )
            )
            persistTaskSnapshot(this, taskId, modelId, "running", "loading", "Loading $modelId...", "", 0, 0L, 0.0, 0, availRamMb())

            val uriStr = (verified["uri"] as? String) ?: ""
            val displayPath = (verified["displayPath"] as? String) ?: ""
            val (localPath, tempStaged) = resolveOnnxLocalPath(uriStr, displayPath, modelId)
            stagedFile = tempStaged

            val env = OrtEnvironment.getEnvironment()
            val opts = OrtSession.SessionOptions().apply {
                setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(2, 4))
            }
            session = try {
                env.createSession(localPath, opts)
            } catch (t: Throwable) {
                val fLen = File(localPath).length()
                val mb = (fLen / (1024.0 * 1024.0))
                throw IllegalStateException(
                    "ONNX load failed for $modelId (${String.format("%.2f", mb)} MB, $fLen bytes): ${t.message}. Re-download $modelId or install Real-ESRGAN general x4v3 in Model Hub.",
                    t
                )
            }

            // Safe 128 px tile ceiling protects 6–8 GB phones from Java/native OOM spikes.
            val tileSize = inspectSquareInputSize(session, 128)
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
                        persistTaskSnapshot(this, taskId, modelId, "cancelled", "cancelled", "Upscale cancelled", "", doneTiles, System.currentTimeMillis() - startedAt, 0.0, 0, availRamMb())
                        emitEvent(mapOf("type" to "cancelled", "taskId" to taskId, "modelId" to modelId))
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
                            if (batch != null && batch.isNotEmpty()) {
                                val first = batch[0]
                                if (first.size == 3) {
                                    // NCHW `[1, 3, H, W]`
                                    val rPlane = first[0]
                                    val gPlane = first[1]
                                    val bPlane = first[2]
                                    for (oy in 0 until outH.coerceAtMost(rPlane.size).coerceAtMost(outTileW)) {
                                        for (ox in 0 until outW.coerceAtMost(rPlane[oy].size).coerceAtMost(outTileW)) {
                                            val rv = rPlane[oy][ox].let { if (it.isFinite()) it.coerceIn(0f, 1f) else 0f }
                                            val gv = gPlane[oy][ox].let { if (it.isFinite()) it.coerceIn(0f, 1f) else 0f }
                                            val bv = bPlane[oy][ox].let { if (it.isFinite()) it.coerceIn(0f, 1f) else 0f }
                                            outPixels[oy * outW + ox] = Color.rgb((rv * 255f).toInt(), (gv * 255f).toInt(), (bv * 255f).toInt())
                                        }
                                    }
                                    outBmp.setPixels(outPixels, 0, outW, x0 * scale, y0 * scale, outW, outH)
                                } else if (first.isNotEmpty() && first[0].isNotEmpty() && first[0][0].size >= 3) {
                                    // NHWC `[1, H, W, 3]`
                                    for (oy in 0 until outH.coerceAtMost(first.size).coerceAtMost(outTileW)) {
                                        for (ox in 0 until outW.coerceAtMost(first[oy].size).coerceAtMost(outTileW)) {
                                            val rgb = first[oy][ox]
                                            val rv = rgb[0].let { if (it.isFinite()) it.coerceIn(0f, 1f) else 0f }
                                            val gv = rgb[1].let { if (it.isFinite()) it.coerceIn(0f, 1f) else 0f }
                                            val bv = rgb[2].let { if (it.isFinite()) it.coerceIn(0f, 1f) else 0f }
                                            outPixels[oy * outW + ox] = Color.rgb((rv * 255f).toInt(), (gv * 255f).toInt(), (bv * 255f).toInt())
                                        }
                                    }
                                    outBmp.setPixels(outPixels, 0, outW, x0 * scale, y0 * scale, outW, outH)
                                }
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
                            "tokensGenerated" to doneTiles,
                            "availRamMb" to availRamMb(),
                            "message" to "Upscaling tile $doneTiles/$totalTiles (${w * scale}×${h * scale})..."
                        )
                    )
                }
            }

            saveBitmapAtomicPng(outBmp, outputPath)
            outBmp.recycle()
            src.recycle()

            val elapsed = System.currentTimeMillis() - startedAt
            persistTaskSnapshot(this, taskId, modelId, "completed", "completed", "4× upscale saved", outputPath, doneTiles, elapsed, 0.0, 0, availRamMb())
            emitEvent(
                mapOf(
                    "type" to "completed",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "outputPath" to outputPath,
                    "elapsedMs" to elapsed
                )
            )
        } catch (t: Throwable) {
            val msg = t.message ?: t.javaClass.simpleName
            persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, System.currentTimeMillis() - startedAt, 0.0, 0, availRamMb(), "ONNX_UPSCALE_FAILED", msg)
            emitEvent(
                mapOf(
                    "type" to "error",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "code" to "ONNX_UPSCALE_FAILED",
                    "message" to msg
                )
            )
        } finally {
            try { session?.close() } catch (_: Throwable) {}
            try { stagedFile?.delete() } catch (_: Throwable) {}
            releaseWakeLock()
            val ramAfter = availRamMb()
            emitEvent(
                mapOf(
                    "type" to "unloaded",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "ramBeforeMb" to ramBefore,
                    "ramAfterMb" to ramAfter
                )
            )
            isBusy = false
            activeTaskId = ""
            activeModelId = ""
            stopSelfSafely()
        }
    }

    /**
     * Executes native `alibaba/MNN 3.2.0` SD 1.5 diffusion (`libMNN.so` + `liblokara_mnn_diffusion.so`)
     * using memory-saving mode (`memoryMode = 0`) so 6–8 GB Android devices stay safe.
     */
    private fun runMnnDiffusionTask(
        taskId: String,
        modelId: String,
        prompt: String,
        outputPath: String,
        steps: Int
    ) {
        activeTaskId = taskId
        activeModelId = modelId
        isBusy = true
        activeCancel.set(false)
        acquireWakeLock()
        val startedAt = System.currentTimeMillis()
        try {
            if (!LokaraMnnRuntime.ensureProbed()) {
                val msg = LokaraMnnRuntime.loadError
                    ?: "Native libMNN.so / liblokara_mnn_diffusion.so not bundled in this build."
                persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, 0L, 0.0, 0, availRamMb(), "MNN_RUNTIME_PENDING", msg)
                emitEvent(
                    mapOf(
                        "type" to "error",
                        "taskId" to taskId,
                        "modelId" to modelId,
                        "code" to "MNN_RUNTIME_PENDING",
                        "message" to msg
                    )
                )
                return
            }

            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "extracting",
                    "availRamMb" to availRamMb(),
                    "message" to "Preparing $modelId diffusion bundle on disk..."
                )
            )
            persistTaskSnapshot(this, taskId, modelId, "running", "extracting", "Preparing $modelId bundle...", "", 0, 0L, 0.0, 0, availRamMb())

            val precheck = LokaraModelStorageBridge.verifyModelLocation(this, modelId)
            val preStatus = (precheck["status"] as? String) ?: "MISSING"
            if (preStatus == "INCOMPATIBLE_BUNDLE" || preStatus == "WRONG_FORMAT") {
                val msg = (precheck["reason"] as? String)
                    ?: "$modelId archive format is incompatible with stock alibaba/MNN 3.2.0."
                persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, 0L, 0.0, 0, availRamMb(), "MNN_BUNDLE_INCOMPATIBLE", msg)
                emitEvent(mapOf("type" to "error", "taskId" to taskId, "modelId" to modelId, "code" to "MNN_BUNDLE_INCOMPATIBLE", "message" to msg))
                return
            }

            val stageDir = LokaraMnnRuntime.extractBundleSafely(this, modelId)
            if (stageDir == null) {
                val msg = (precheck["reason"] as? String)
                    ?: "Model archive for $modelId not found or unreadable on phone memory."
                persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, 0L, 0.0, 0, availRamMb(), preStatus, msg)
                emitEvent(mapOf("type" to "error", "taskId" to taskId, "modelId" to modelId, "code" to preStatus, "message" to msg))
                return
            }

            val missing = LokaraMnnRuntime.missingSd15Files(stageDir)
            if (missing.isNotEmpty()) {
                val isNezumi = LokaraMnnRuntime.isNezumiFormatDir(stageDir)
                val msg = if (isNezumi) {
                    "$modelId uses the nezumi-ai split-embedding format (clip_v2.mnn / token_emb.bin / vae_decoder_fp16.mnn / tokenizer.json), which cannot run on stock alibaba/MNN 3.2.0. Missing stock graphs: ${missing.joinToString(", ")}. Install the official alibaba/MNN SD 1.5 bundle from Model Hub."
                } else {
                    "SD 1.5 bundle for $modelId is missing required alibaba/MNN 3.2.0 files: ${missing.joinToString(", ")}."
                }
                val errCode = if (isNezumi) "MNN_BUNDLE_INCOMPATIBLE" else "MNN_BUNDLE_INCOMPLETE"
                persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, 0L, 0.0, 0, availRamMb(), errCode, msg)
                emitEvent(mapOf("type" to "error", "taskId" to taskId, "modelId" to modelId, "code" to errCode, "message" to msg))
                return
            }

            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()

            emitEvent(
                mapOf(
                    "type" to "phase",
                    "taskId" to taskId,
                    "modelId" to modelId,
                    "phase" to "generating",
                    "availRamMb" to availRamMb(),
                    "message" to "Running $modelId SD 1.5 diffusion ($steps steps, CPU memory-safe mode)..."
                )
            )
            val safeSeed = (System.currentTimeMillis() and 0x7FFFFFFF).toInt()
            val ok = LokaraMnnRuntime.nativeRunDiffusion(
                modelDir = stageDir.absolutePath,
                prompt = prompt,
                outputPath = outFile.absolutePath,
                steps = steps,
                seed = safeSeed,
                callback = object : LokaraMnnRuntime.ProgressCallback {
                    override fun onProgress(percent: Int) {
                        val elapsed = (System.currentTimeMillis() - startedAt).coerceAtLeast(1L)
                        persistTaskSnapshot(
                            this@LokaraInferenceService,
                            taskId,
                            modelId,
                            "running",
                            "generating",
                            "Generating photoreal plate ($percent%)...",
                            "",
                            percent,
                            elapsed,
                            0.0,
                            0,
                            availRamMb()
                        )
                        emitEvent(
                            mapOf(
                                "type" to "token",
                                "taskId" to taskId,
                                "modelId" to modelId,
                                "token" to "",
                                "tokensGenerated" to percent,
                                "elapsedMs" to elapsed,
                                "availRamMb" to availRamMb()
                            )
                        )
                    }
                }
            )
            val elapsedMs = (System.currentTimeMillis() - startedAt).coerceAtLeast(1L)
            if (ok && outFile.exists() && outFile.length() > 1024L) {
                persistTaskSnapshot(
                    this,
                    taskId,
                    modelId,
                    "completed",
                    "completed",
                    "Generated photoreal SD 1.5 plate (${outFile.length() / 1024} KB).",
                    outFile.absolutePath,
                    100,
                    elapsedMs,
                    0.0,
                    0,
                    availRamMb()
                )
                emitEvent(
                    mapOf(
                        "type" to "completed",
                        "taskId" to taskId,
                        "modelId" to modelId,
                        "text" to outFile.absolutePath,
                        "outputPath" to outFile.absolutePath,
                        "tokensGenerated" to 100,
                        "elapsedMs" to elapsedMs,
                        "availRamMb" to availRamMb()
                    )
                )
            } else {
                val msg = "MNN diffusion returned failure for $modelId (output size=${outFile.length()} bytes)."
                persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, elapsedMs, 0.0, 0, availRamMb(), "MNN_EXECUTION_FAILED", msg)
                emitEvent(
                    mapOf(
                        "type" to "error",
                        "taskId" to taskId,
                        "modelId" to modelId,
                        "code" to "MNN_EXECUTION_FAILED",
                        "message" to msg
                    )
                )
            }
        } catch (t: Throwable) {
            val msg = t.message ?: t.javaClass.simpleName
            persistTaskSnapshot(this, taskId, modelId, "error", "error", msg, "", 0, System.currentTimeMillis() - startedAt, 0.0, 0, availRamMb(), "MNN_EXCEPTION", msg)
            emitEvent(mapOf("type" to "error", "taskId" to taskId, "modelId" to modelId, "code" to "MNN_EXCEPTION", "message" to msg))
        } finally {
            releaseWakeLock()
            isBusy = false
            activeTaskId = ""
            activeModelId = ""
            stopSelfSafely()
        }
    }

    private fun stopSelfSafely(force: Boolean = false) {
        if (!force && pipelineSessionActive.get()) {
            enterForeground(
                "LOKARA 3D World Pipeline",
                "Model unloaded cleanly — preparing next sequential stage..."
            )
            return
        }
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
