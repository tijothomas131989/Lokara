package com.lokara.studio

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Debug
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * MainActivity with zero synchronous startup I/O or diagnostics in onCreate()
 * (Constitution Part VI.1). Registers native 3D viewport, MediaCodec exporter,
 * crash/incident recorder, notification channels, background Foreground Service,
 * scoped-storage report exporter, and shared phone-memory model import/export.
 */
class MainActivity : FlutterActivity() {
    private var viewportPlugin: LokaraFilamentViewportPlugin? = null
    private var videoExporter: LokaraMediaCodecExporter? = null
    private var modelStorageBridge: LokaraModelStorageBridge? = null
    private var projectImportBridge: LokaraProjectImportBridge? = null
    private var profileBridge: LokaraProfileBridge? = null
    private var assetImportBridge: LokaraAssetImportBridge? = null
    private var appLockHelper: LokaraAppLockHelper? = null
    private var ttsHelper: LokaraTtsHelper? = null
    private var runtimeEnvChannel: MethodChannel? = null
    private var notificationChannel: MethodChannel? = null
    private var backgroundChannel: MethodChannel? = null
    private var modelStorageChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val storageExecutor = java.util.concurrent.Executors.newSingleThreadExecutor()
    private var lastCpuTotal: Long = 0L
    private var lastCpuIdle: Long = 0L
    private var pendingNotifPermResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        LokaraIncidentRecorder.installUncaughtHandler(this)
        super.onCreate(savedInstanceState)
        LokaraNotificationManager.ensureChannels(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        viewportPlugin = LokaraFilamentViewportPlugin(flutterEngine.renderer, this).also {
            it.register(flutterEngine)
        }
        videoExporter = LokaraMediaCodecExporter().also {
            it.register(flutterEngine)
        }
        modelStorageBridge = LokaraModelStorageBridge(this)
        projectImportBridge = LokaraProjectImportBridge(this)
        profileBridge = LokaraProfileBridge(this)
        assetImportBridge = LokaraAssetImportBridge(this)
        appLockHelper = LokaraAppLockHelper(this)
        ttsHelper = LokaraTtsHelper(this)

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val channel = MethodChannel(messenger, "com.lokara.studio/runtime_env")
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
                "exportTextReport" -> {
                    val fileName = call.argument<String>("fileName") ?: "Lokara_Diagnostics.txt"
                    val content = call.argument<String>("content") ?: ""
                    try {
                        val saved = saveTextReportToDownloads(fileName, content)
                        result.success(mapOf("ok" to true, "path" to saved))
                    } catch (t: Throwable) {
                        result.error("EXPORT_REPORT_FAILED", t.message ?: "Failed to save report", null)
                    }
                }
                "shareTextReport" -> {
                    val title = call.argument<String>("title") ?: "LOKARA Diagnostics Report"
                    val content = call.argument<String>("content") ?: ""
                    val ok = try {
                        val shareIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_SUBJECT, title)
                            putExtra(Intent.EXTRA_TEXT, content)
                        }
                        startActivity(Intent.createChooser(shareIntent, "Share LOKARA Report"))
                        true
                    } catch (_: Throwable) {
                        false
                    }
                    result.success(ok)
                }
                "recordIncident" -> {
                    LokaraIncidentRecorder.record(
                        context = this,
                        incidentId = call.argument<String>("incidentId") ?: "INC-${System.currentTimeMillis()}",
                        subsystemName = call.argument<String>("subsystemName") ?: "Runtime",
                        timestampUtc = call.argument<String>("timestampUtc") ?: "",
                        whatHappened = call.argument<String>("whatHappened") ?: "",
                        whyItHappened = call.argument<String>("whyItHappened") ?: "",
                        whatWasAffected = call.argument<String>("whatWasAffected") ?: "LOKARA runtime",
                        whatWasDone = call.argument<String>("whatWasDone") ?: "Logged automatically.",
                        currentStatus = call.argument<String>("currentStatus") ?: "RECORDED"
                    )
                    result.success(true)
                }
                "listIncidents" -> result.success(LokaraIncidentRecorder.list(this))
                "clearIncidents" -> {
                    LokaraIncidentRecorder.clear(this)
                    result.success(true)
                }
                "resolveIncidentsByPrefix" -> {
                    val prefix = call.argument<String>("prefix") ?: ""
                    result.success(LokaraIncidentRecorder.resolveBySubsystemPrefix(this, prefix))
                }
                "getNetworkStatus" -> {
                    val (hasInternet, isWifi) = LokaraBackgroundService.queryNetworkState(this)
                    result.success(
                        mapOf(
                            "hasInternet" to hasInternet,
                            "isWifi" to isWifi,
                            "isMetered" to (!isWifi && hasInternet)
                        )
                    )
                }
                "pickAndSaveAvatar" -> {
                    val bridge = profileBridge
                    if (bridge == null) {
                        result.error("UNAVAILABLE", "Profile bridge unavailable.", null)
                    } else {
                        bridge.startPickAvatar(result)
                    }
                }
                "removeAvatar" -> {
                    result.success(profileBridge?.removeAvatar() ?: false)
                }
                "pickAndImportGlbAsset" -> {
                    val bridge = assetImportBridge
                    val projectId = call.argument<String>("projectId") ?: "default"
                    val worldId = call.argument<String>("worldId") ?: "imported_world"
                    if (bridge == null) {
                        result.error("UNAVAILABLE", "Asset import bridge unavailable.", null)
                    } else {
                        bridge.startPickGlbAsset(projectId, worldId, result)
                    }
                }
                "pickAndImportSkyPhoto" -> {
                    val bridge = assetImportBridge
                    val projectId = call.argument<String>("projectId") ?: "default"
                    val worldId = call.argument<String>("worldId") ?: "imported_world"
                    if (bridge == null) {
                        result.error("UNAVAILABLE", "Asset import bridge unavailable.", null)
                    } else {
                        bridge.startPickSkyPhoto(projectId, worldId, result)
                    }
                }
                "canUseAppLock" -> {
                    val helper = appLockHelper
                    if (helper == null) {
                        result.success(mapOf("supported" to false, "reason" to "Unavailable"))
                    } else {
                        result.success(helper.canUseAppLock())
                    }
                }
                "authenticateAppLock" -> {
                    val helper = appLockHelper
                    if (helper == null) {
                        result.success(mapOf("ok" to false, "error" to "Unavailable"))
                    } else {
                        val title = call.argument<String>("title") ?: "Unlock LOKARA"
                        val subtitle = call.argument<String>("subtitle") ?: "Verify your identity to access your projects"
                        helper.authenticate(title, subtitle, result)
                    }
                }
                "getAvailableTtsLanguages" -> {
                    result.success(ttsHelper?.getAvailableLanguageTags() ?: emptyList<String>())
                }
                "speakTtsPreview" -> {
                    val lang = call.argument<String>("languageCode") ?: "en-US"
                    val text = call.argument<String>("text") ?: "Hello from LOKARA."
                    result.success(ttsHelper?.speakPreview(lang, text) ?: false)
                }
                "stopTts" -> {
                    ttsHelper?.stop()
                    result.success(true)
                }
                "rasterizeTextOverlay" -> {
                    val text = call.argument<String>("text") ?: ""
                    val fontPath = call.argument<String>("fontPath")
                    val outputPath = call.argument<String>("outputPath") ?: ""
                    val fontSizePx = (call.argument<Number>("fontSizePx")?.toFloat()) ?: 48f
                    val maxWidthPx = (call.argument<Number>("maxWidthPx")?.toInt()) ?: 1024
                    val rtl = call.argument<Boolean>("rtl") ?: false
                    if (outputPath.isBlank()) {
                        result.error("INVALID_PATH", "outputPath is required", null)
                    } else {
                        try {
                            result.success(
                                LokaraTextRasterizer.rasterizeToPngFile(
                                    text = text,
                                    fontPath = fontPath,
                                    outputPath = outputPath,
                                    fontSizePx = fontSizePx,
                                    maxWidthPx = maxWidthPx,
                                    rtl = rtl
                                )
                            )
                        } catch (t: Throwable) {
                            result.error("RASTERIZE_FAILED", t.message ?: "Text rasterization failed", null)
                        }
                    }
                }
                "openBatteryOptimizationSettings" -> {
                    val ok = try {
                        val i = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(i)
                        true
                    } catch (_: Throwable) {
                        false
                    }
                    result.success(ok)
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

        val notifCh = MethodChannel(messenger, "com.lokara.studio/notifications")
        notifCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> result.success(
                    mapOf(
                        "granted" to LokaraNotificationManager.isPermissionGranted(this),
                        "sdkInt" to Build.VERSION.SDK_INT
                    )
                )
                "requestPermission" -> {
                    if (LokaraNotificationManager.isPermissionGranted(this)) {
                        result.success(true)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        pendingNotifPermResult = result
                        LokaraNotificationManager.requestPermission(this)
                    } else {
                        result.success(LokaraNotificationManager.isPermissionGranted(this))
                    }
                }
                "openSettings" -> {
                    LokaraNotificationManager.openSystemSettings(this)
                    result.success(true)
                }
                "postAlert" -> {
                    val title = call.argument<String>("title") ?: "LOKARA"
                    val text = call.argument<String>("text") ?: ""
                    val id = call.argument<Int>("id") ?: (System.currentTimeMillis().toInt())
                    LokaraNotificationManager.postAlert(this, id, title, text)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        notificationChannel = notifCh

        val bgCh = MethodChannel(messenger, "com.lokara.studio/background_jobs")
        bgCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "startModelDownload" -> {
                    val wifiOnlyArg = call.argument<Boolean>("wifiOnly") ?: LokaraBackgroundService.wifiOnlyEnabled
                    LokaraBackgroundService.wifiOnlyEnabled = wifiOnlyArg
                    val intent = Intent(this, LokaraBackgroundService::class.java).apply {
                        action = LokaraBackgroundService.ACTION_START_MODEL_DOWNLOAD
                        putExtra(LokaraBackgroundService.EXTRA_MODEL_ID, call.argument<String>("modelId") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_DISPLAY_NAME, call.argument<String>("displayName") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_FILE_FORMAT, call.argument<String>("fileFormat") ?: "gguf")
                        putExtra(LokaraBackgroundService.EXTRA_CATEGORY, call.argument<String>("category") ?: "shared")
                        putExtra(LokaraBackgroundService.EXTRA_URL, call.argument<String>("url") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_SHA256, call.argument<String>("sha256") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_SIZE_BYTES, (call.argument<Number>("sizeBytes")?.toLong()) ?: 0L)
                        putExtra(LokaraBackgroundService.EXTRA_DEST_SUBDIR, "models")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_KIND, "model_download")
                        putExtra(LokaraBackgroundService.EXTRA_WIFI_ONLY, wifiOnlyArg)
                        val bundleJson = call.argument<String>("bundleFilesJson") ?: ""
                        if (bundleJson.isNotEmpty()) {
                            putExtra(LokaraBackgroundService.EXTRA_BUNDLE_FILES_JSON, bundleJson)
                        }
                    }
                    try {
                        LokaraBackgroundService.startForegroundSafe(this, intent)
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("BG_START_FAILED", t.message ?: "Unable to start download service.", null)
                    }
                }
                "startFileDownload" -> {
                    val wifiOnlyArg = call.argument<Boolean>("wifiOnly") ?: LokaraBackgroundService.wifiOnlyEnabled
                    val intent = Intent(this, LokaraBackgroundService::class.java).apply {
                        action = LokaraBackgroundService.ACTION_START_MODEL_DOWNLOAD
                        putExtra(LokaraBackgroundService.EXTRA_MODEL_ID, call.argument<String>("jobId") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_DISPLAY_NAME, call.argument<String>("displayName") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_URL, call.argument<String>("url") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_SHA256, call.argument<String>("sha256") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_SIZE_BYTES, (call.argument<Number>("sizeBytes")?.toLong()) ?: 0L)
                        putExtra(LokaraBackgroundService.EXTRA_DEST_SUBDIR, call.argument<String>("destSubdir") ?: "languages")
                        putExtra(LokaraBackgroundService.EXTRA_FILE_NAME, call.argument<String>("fileName") ?: "")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_KIND, call.argument<String>("jobKind") ?: "language_asset")
                        putExtra(LokaraBackgroundService.EXTRA_WIFI_ONLY, wifiOnlyArg)
                    }
                    try {
                        LokaraBackgroundService.startForegroundSafe(this, intent)
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("BG_START_FAILED", t.message ?: "Unable to start file download service.", null)
                    }
                }
                "setDownloadPolicy" -> {
                    val wifiOnly = call.argument<Boolean>("wifiOnly") ?: true
                    LokaraBackgroundService.wifiOnlyEnabled = wifiOnly
                    result.success(true)
                }
                "pauseModelDownload" -> {
                    val intent = Intent(this, LokaraBackgroundService::class.java).apply {
                        action = LokaraBackgroundService.ACTION_PAUSE_MODEL_DOWNLOAD
                        putExtra(LokaraBackgroundService.EXTRA_MODEL_ID, call.argument<String>("modelId") ?: "")
                    }
                    startService(intent)
                    result.success(true)
                }
                "cancelModelDownload" -> {
                    val intent = Intent(this, LokaraBackgroundService::class.java).apply {
                        action = LokaraBackgroundService.ACTION_CANCEL_MODEL_DOWNLOAD
                        putExtra(LokaraBackgroundService.EXTRA_MODEL_ID, call.argument<String>("modelId") ?: "")
                    }
                    startService(intent)
                    result.success(true)
                }
                "updateJob" -> {
                    val intent = Intent(this, LokaraBackgroundService::class.java).apply {
                        action = LokaraBackgroundService.ACTION_UPDATE_JOB
                        putExtra(LokaraBackgroundService.EXTRA_JOB_ID, call.argument<String>("jobId") ?: "job")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_TITLE, call.argument<String>("title") ?: "LOKARA Background Task")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_TEXT, call.argument<String>("text") ?: "Working...")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_PROGRESS, call.argument<Int>("progress") ?: -1)
                    }
                    LokaraBackgroundService.startForegroundSafe(this, intent)
                    result.success(true)
                }
                "finishJob" -> {
                    val intent = Intent(this, LokaraBackgroundService::class.java).apply {
                        action = LokaraBackgroundService.ACTION_FINISH_JOB
                        putExtra(LokaraBackgroundService.EXTRA_JOB_ID, call.argument<String>("jobId") ?: "job")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_TITLE, call.argument<String>("title") ?: "LOKARA Task")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_TEXT, call.argument<String>("text") ?: "Completed")
                        putExtra(LokaraBackgroundService.EXTRA_JOB_SUCCESS, call.argument<Boolean>("ok") ?: true)
                    }
                    startService(intent)
                    result.success(true)
                }
                "listActiveJobs" -> result.success(LokaraBackgroundService.snapshotActiveJobs())
                else -> result.notImplemented()
            }
        }
        backgroundChannel = bgCh

        EventChannel(messenger, "com.lokara.studio/background_job_events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    LokaraBackgroundService.eventSink = events
                    if (events != null) {
                        for (snapshot in LokaraBackgroundService.snapshotActiveJobs()) {
                            events.success(snapshot)
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    LokaraBackgroundService.eventSink = null
                }
            }
        )

        val aiCh = MethodChannel(messenger, "com.lokara.studio/ai_runtime")
        aiCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "probeRuntime" -> result.success(LokaraInferenceService.probeRuntime(this))
                "runLlm" -> {
                    val intent = Intent(this, LokaraInferenceService::class.java).apply {
                        action = LokaraInferenceService.ACTION_RUN_LLM
                        putExtra(LokaraInferenceService.EXTRA_TASK_ID, call.argument<String>("taskId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_MODEL_ID, call.argument<String>("modelId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_SYSTEM_PROMPT, call.argument<String>("systemPrompt") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_USER_PROMPT, call.argument<String>("userPrompt") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_GRAMMAR, call.argument<String>("grammar") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_MAX_TOKENS, call.argument<Int>("maxTokens") ?: 1400)
                        putExtra(LokaraInferenceService.EXTRA_CONTEXT_TOKENS, call.argument<Int>("contextTokens") ?: 4096)
                        putExtra(
                            LokaraInferenceService.EXTRA_TEMPERATURE,
                            (call.argument<Number>("temperature")?.toFloat()) ?: 0.35f
                        )
                    }
                    try {
                        LokaraInferenceService.startForegroundSafe(this, intent)
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("AI_START_FAILED", t.message ?: "Unable to start AI runtime service.", null)
                    }
                }
                "runOnnxDepth" -> {
                    val intent = Intent(this, LokaraInferenceService::class.java).apply {
                        action = LokaraInferenceService.ACTION_RUN_ONNX_DEPTH
                        putExtra(LokaraInferenceService.EXTRA_TASK_ID, call.argument<String>("taskId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_MODEL_ID, call.argument<String>("modelId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_INPUT_IMAGE_PATH, call.argument<String>("inputImagePath") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_OUTPUT_PATH, call.argument<String>("outputPath") ?: "")
                    }
                    try {
                        LokaraInferenceService.startForegroundSafe(this, intent)
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("DEPTH_START_FAILED", t.message ?: "Unable to start depth runtime service.", null)
                    }
                }
                "runOnnxUpscale" -> {
                    val intent = Intent(this, LokaraInferenceService::class.java).apply {
                        action = LokaraInferenceService.ACTION_RUN_ONNX_UPSCALE
                        putExtra(LokaraInferenceService.EXTRA_TASK_ID, call.argument<String>("taskId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_MODEL_ID, call.argument<String>("modelId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_INPUT_IMAGE_PATH, call.argument<String>("inputImagePath") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_OUTPUT_PATH, call.argument<String>("outputPath") ?: "")
                    }
                    try {
                        LokaraInferenceService.startForegroundSafe(this, intent)
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("UPSCALE_START_FAILED", t.message ?: "Unable to start upscale runtime service.", null)
                    }
                }
                "runMnnDiffusion" -> {
                    val intent = Intent(this, LokaraInferenceService::class.java).apply {
                        action = LokaraInferenceService.ACTION_RUN_MNN_DIFFUSION
                        putExtra(LokaraInferenceService.EXTRA_TASK_ID, call.argument<String>("taskId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_MODEL_ID, call.argument<String>("modelId") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_USER_PROMPT, call.argument<String>("prompt") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_OUTPUT_PATH, call.argument<String>("outputPath") ?: "")
                        putExtra(LokaraInferenceService.EXTRA_STEPS, call.argument<Int>("steps") ?: 4)
                    }
                    try {
                        LokaraInferenceService.startForegroundSafe(this, intent)
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("MNN_START_FAILED", t.message ?: "Unable to start MNN runtime service.", null)
                    }
                }
                "inspectMnnBundle" -> {
                    val modelId = call.argument<String>("modelId") ?: ""
                    Thread {
                        val report = LokaraMnnRuntime.inspectBundleZip(this, modelId)
                        runOnUiThread { result.success(report) }
                    }.start()
                }
                "cancel" -> {
                    LokaraInferenceService.requestCancel()
                    result.success(true)
                }
                "getActiveTaskState" -> {
                    result.success(LokaraInferenceService.getActiveTaskState(this))
                }
                "beginPipelineSession" -> {
                    val label = call.argument<String>("label") ?: "LOKARA 3D World Pipeline"
                    val intent = Intent(this, LokaraInferenceService::class.java).apply {
                        action = LokaraInferenceService.ACTION_BEGIN_PIPELINE_SESSION
                        putExtra(LokaraInferenceService.EXTRA_PIPELINE_LABEL, label)
                    }
                    try {
                        LokaraInferenceService.startForegroundSafe(this, intent)
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("SESSION_START_FAILED", t.message ?: "Unable to start pipeline foreground session.", null)
                    }
                }
                "endPipelineSession" -> {
                    LokaraInferenceService.endPipelineSession()
                    result.success(true)
                }
                "getTaskState" -> {
                    val tid = call.argument<String>("taskId") ?: ""
                    result.success(if (tid.isEmpty()) null else LokaraInferenceService.getTaskState(this, tid))
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "com.lokara.studio/ai_runtime_events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    LokaraInferenceService.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    LokaraInferenceService.eventSink = null
                }
            }
        )

        val msCh = MethodChannel(messenger, "com.lokara.studio/model_storage")
        msCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "exportModel" -> {
                    val bridge = modelStorageBridge
                    if (bridge == null) {
                        result.error("UNAVAILABLE", "Model storage bridge unavailable.", null)
                        return@setMethodCallHandler
                    }
                    bridge.exportModelToPhoneMemory(
                        modelId = call.argument<String>("modelId") ?: "",
                        category = call.argument<String>("category") ?: "world",
                        fileFormat = call.argument<String>("fileFormat") ?: "gguf",
                        sha256 = call.argument<String>("sha256") ?: "",
                        result = result
                    )
                }
                "importModel" -> {
                    val bridge = modelStorageBridge
                    if (bridge == null) {
                        result.error("UNAVAILABLE", "Model storage bridge unavailable.", null)
                        return@setMethodCallHandler
                    }
                    bridge.startImportPicker(
                        category = call.argument<String>("category") ?: "world",
                        modelId = call.argument<String>("modelId") ?: "",
                        result = result
                    )
                }
                "chooseModelsFolder" -> {
                    val bridge = modelStorageBridge
                    if (bridge == null) {
                        result.error("UNAVAILABLE", "Model storage bridge unavailable.", null)
                        return@setMethodCallHandler
                    }
                    bridge.startFolderPicker(result)
                }
                "listModelLocations" -> {
                    storageExecutor.execute {
                        val snap = try {
                            LokaraModelStorageBridge.getRegistrySnapshot(this)
                        } catch (_: Throwable) {
                            mapOf("defaultFolderUri" to "", "defaultFolderLabel" to "Download/LOKARA/Models", "models" to emptyMap<String, Any?>())
                        }
                        runOnUiThread { result.success(snap) }
                    }
                }
                "resolveModelLocation" -> {
                    val modelId = call.argument<String>("modelId") ?: ""
                    storageExecutor.execute {
                        val res = try {
                            LokaraModelStorageBridge.verifyModelLocation(this, modelId)
                        } catch (t: Throwable) {
                            mapOf(
                                "exists" to false,
                                "status" to "MISSING",
                                "modelId" to modelId,
                                "reason" to (t.message ?: "Unable to verify model location.")
                            )
                        }
                        runOnUiThread { result.success(res) }
                    }
                }
                "removeModelLocation" -> {
                    val modelId = call.argument<String>("modelId") ?: ""
                    storageExecutor.execute {
                        val ok = try {
                            LokaraModelStorageBridge.removeModelLocation(this, modelId)
                        } catch (_: Throwable) {
                            false
                        }
                        runOnUiThread { result.success(ok) }
                    }
                }
                "importProjectBundle" -> {
                    val bridge = projectImportBridge
                    if (bridge == null) {
                        result.error("UNAVAILABLE", "Project import bridge unavailable.", null)
                        return@setMethodCallHandler
                    }
                    bridge.startImportPicker(result)
                }
                else -> result.notImplemented()
            }
        }
        modelStorageChannel = msCh
    }

    private fun saveTextReportToDownloads(fileName: String, content: String): String {
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val relPath = "Download/LOKARA/Reports"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                put(MediaStore.Downloads.MIME_TYPE, "text/plain")
                put(MediaStore.Downloads.RELATIVE_PATH, relPath)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Cannot create Downloads entry.")
            try {
                contentResolver.openOutputStream(uri)?.use { out ->
                    out.write(content.toByteArray(Charsets.UTF_8))
                } ?: throw IllegalStateException("Cannot open Downloads output stream.")
                val done = ContentValues().apply {
                    put(MediaStore.Downloads.IS_PENDING, 0)
                }
                contentResolver.update(uri, done, null, null)
            } catch (t: Throwable) {
                contentResolver.delete(uri, null, null)
                throw t
            }
            return "$relPath/$safeName"
        }
        @Suppress("DEPRECATION")
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            "LOKARA/Reports"
        ).apply { mkdirs() }
        val file = File(dir, safeName)
        file.writeText(content, Charsets.UTF_8)
        return file.absolutePath
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (modelStorageBridge?.handleActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        if (projectImportBridge?.handleActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        if (profileBridge?.handleActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        if (assetImportBridge?.handleActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        if (appLockHelper?.handleActivityResult(requestCode, resultCode) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == LokaraNotificationManager.REQ_POST_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotifPermResult?.success(granted)
            pendingNotifPermResult = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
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
        LokaraInferenceService.requestCancel()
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
        val rawLevel = batteryIntent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val rawScale = batteryIntent?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val batteryLevelPct: Int? = if (rawLevel >= 0 && rawScale > 0) {
            ((rawLevel * 100) / rawScale).coerceIn(0, 100)
        } else {
            null
        }
        val chargeStatus = batteryIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val isCharging = chargeStatus == BatteryManager.BATTERY_STATUS_CHARGING ||
            chargeStatus == BatteryManager.BATTERY_STATUS_FULL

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
            "batteryLevelPct" to batteryLevelPct,
            "isCharging" to isCharging,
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
        modelStorageBridge?.shutdown()
        projectImportBridge?.shutdown()
        profileBridge?.shutdown()
        assetImportBridge?.shutdown()
        ttsHelper?.shutdown()
        storageExecutor.shutdown()
        super.onDestroy()
    }
}
