package com.lokara.studio

import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import io.flutter.plugin.common.EventChannel
import java.io.EOFException
import java.io.File
import java.io.IOException
import java.io.InterruptedIOException
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Authoritative Android Foreground Service for ALL long-running LOKARA tasks:
 * - Crash-free O(1)-RAM HTTPS downloads (128 KB fixed buffer + Range resume + off-thread SHA-256)
 * - Serialized queue (default 1 concurrent heavy download to eliminate bandwidth timeouts)
 * - ConnectivityManager pre-flight & mid-stream Wi-Fi-only enforcement
 * - Automatic exponential-backoff retry (3s -> 10s -> 30s) on transient network drops
 * - Auto-resolves prior INTERRUPTED download incidents when verification succeeds
 * - Supports both AI models and World Language packs/voices/fonts cleanly
 */
class LokaraBackgroundService : Service() {
    companion object {
        const val ACTION_START_MODEL_DOWNLOAD = "com.lokara.studio.action.START_MODEL_DOWNLOAD"
        const val ACTION_PAUSE_MODEL_DOWNLOAD = "com.lokara.studio.action.PAUSE_MODEL_DOWNLOAD"
        const val ACTION_CANCEL_MODEL_DOWNLOAD = "com.lokara.studio.action.CANCEL_MODEL_DOWNLOAD"
        const val ACTION_UPDATE_JOB = "com.lokara.studio.action.UPDATE_JOB"
        const val ACTION_FINISH_JOB = "com.lokara.studio.action.FINISH_JOB"
        const val ACTION_SET_POLICY = "com.lokara.studio.action.SET_POLICY"

        const val EXTRA_MODEL_ID = "modelId"
        const val EXTRA_DISPLAY_NAME = "displayName"
        const val EXTRA_FILE_FORMAT = "fileFormat"
        const val EXTRA_CATEGORY = "category"
        const val EXTRA_URL = "url"
        const val EXTRA_SHA256 = "sha256"
        const val EXTRA_SIZE_BYTES = "sizeBytes"
        const val EXTRA_DEST_SUBDIR = "destSubdir"
        const val EXTRA_FILE_NAME = "fileName"
        const val EXTRA_JOB_KIND = "jobKind"
        const val EXTRA_WIFI_ONLY = "wifiOnly"
        const val EXTRA_JOB_ID = "jobId"
        const val EXTRA_JOB_TITLE = "jobTitle"
        const val EXTRA_JOB_TEXT = "jobText"
        const val EXTRA_JOB_PROGRESS = "jobProgress"
        const val EXTRA_JOB_SUCCESS = "jobSuccess"
        const val EXTRA_BUNDLE_FILES_JSON = "bundleFilesJson"

        private const val FG_NOTIFICATION_ID = 4201
        private val RETRY_DELAYS_MS = longArrayOf(3_000L, 10_000L, 30_000L)
        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        var eventSink: EventChannel.EventSink? = null

        @Volatile
        var wifiOnlyEnabled: Boolean = true

        @Volatile
        var thermalProtectionEnabled: Boolean = true

        private val cancelFlags = ConcurrentHashMap<String, AtomicBoolean>()
        private val pauseFlags = ConcurrentHashMap<String, AtomicBoolean>()
        private val activeJobs = ConcurrentHashMap<String, Map<String, Any?>>()

        fun emitEvent(payload: Map<String, Any?>) {
            mainHandler.post {
                try {
                    eventSink?.success(payload)
                } catch (_: Throwable) {
                }
            }
        }

        fun snapshotActiveJobs(): List<Map<String, Any?>> = activeJobs.values.toList()

        fun startForegroundSafe(context: Context, intent: Intent) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun queryNetworkState(context: Context): Pair<Boolean, Boolean> {
            return try {
                val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                val network = cm.activeNetwork ?: return Pair(false, false)
                val caps = cm.getNetworkCapabilities(network) ?: return Pair(false, false)
                val isWifi = caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
                // Require NET_CAPABILITY_INTERNET (avoid false offline blocks when VALIDATED lags on cellular/VPN)
                val hasInternet = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) || isWifi
                Pair(hasInternet, isWifi)
            } catch (_: Throwable) {
                // Fail open only if platform cannot inspect network
                Pair(true, true)
            }
        }
    }

    // Serialized queue: 1 heavy download at a time prevents mobile bandwidth contention timeouts
    private val downloadExecutor = Executors.newSingleThreadExecutor()
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        LokaraNotificationManager.ensureChannels(this)
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "lokara:background_jobs"
            ).apply {
                setReferenceCounted(false)
                acquire(60L * 60L * 1000L) // bounded 60-minute safety cap
            }
        } catch (_: Throwable) {
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Throwable) {
        }
    }

    private fun enterForeground(title: String, text: String, progress: Int, modelId: String? = null) {
        val pausePi = if (modelId != null) {
            PendingIntent.getService(
                this,
                modelId.hashCode(),
                Intent(this, LokaraBackgroundService::class.java).apply {
                    action = ACTION_PAUSE_MODEL_DOWNLOAD
                    putExtra(EXTRA_MODEL_ID, modelId)
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        } else null
        val cancelPi = if (modelId != null) {
            PendingIntent.getService(
                this,
                modelId.hashCode() + 17,
                Intent(this, LokaraBackgroundService::class.java).apply {
                    action = ACTION_CANCEL_MODEL_DOWNLOAD
                    putExtra(EXTRA_MODEL_ID, modelId)
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        } else null

        val notif = LokaraNotificationManager.buildProgressNotification(
            context = this,
            channelId = if (modelId != null) {
                LokaraNotificationManager.CHANNEL_DOWNLOADS
            } else {
                LokaraNotificationManager.CHANNEL_RENDER_JOBS
            },
            title = title,
            text = text,
            progressPct = progress,
            indeterminate = progress < 0,
            pauseIntent = pausePi,
            cancelIntent = cancelPi
        )

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val fgsType = if (modelId != null) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING
                } else {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                }
                startForeground(FG_NOTIFICATION_ID, notif, fgsType)
            } else {
                startForeground(FG_NOTIFICATION_ID, notif)
            }
        } catch (_: Throwable) {
            // Keep service alive for in-app transfers if OEM/Android 14+ restricts FGS start momentarily
        }
    }

    private fun maybeStopWhenIdle() {
        if (activeJobs.isEmpty()) {
            releaseWakeLock()
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: return START_NOT_STICKY
        when (action) {
            ACTION_SET_POLICY -> {
                if (intent.hasExtra(EXTRA_WIFI_ONLY)) {
                    wifiOnlyEnabled = intent.getBooleanExtra(EXTRA_WIFI_ONLY, true)
                }
            }
            ACTION_START_MODEL_DOWNLOAD -> {
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: return START_NOT_STICKY
                val displayName = intent.getStringExtra(EXTRA_DISPLAY_NAME) ?: modelId
                val fileFormat = intent.getStringExtra(EXTRA_FILE_FORMAT) ?: "gguf"
                val category = intent.getStringExtra(EXTRA_CATEGORY) ?: "shared"
                val url = intent.getStringExtra(EXTRA_URL) ?: ""
                val bundleFilesJson = intent.getStringExtra(EXTRA_BUNDLE_FILES_JSON) ?: ""
                if (url.isBlank() && bundleFilesJson.isBlank()) return START_NOT_STICKY
                val sha256 = intent.getStringExtra(EXTRA_SHA256) ?: ""
                val estTotal = intent.getLongExtra(EXTRA_SIZE_BYTES, 0L)
                val destSubdir = intent.getStringExtra(EXTRA_DEST_SUBDIR) ?: "models"
                val customFileName = intent.getStringExtra(EXTRA_FILE_NAME) ?: ""
                val jobKind = intent.getStringExtra(EXTRA_JOB_KIND) ?: "model_download"
                val wifiOnlyForCall = if (intent.hasExtra(EXTRA_WIFI_ONLY)) {
                    intent.getBooleanExtra(EXTRA_WIFI_ONLY, wifiOnlyEnabled)
                } else {
                    wifiOnlyEnabled
                }

                // Prevent duplicate queuing if already actively downloading
                val existingState = activeJobs[modelId]?.get("state") as? String
                if (existingState == "downloading" || existingState == "queued" || existingState == "verifying") {
                    return START_NOT_STICKY
                }

                cancelFlags[modelId] = AtomicBoolean(false)
                pauseFlags[modelId] = AtomicBoolean(false)
                activeJobs[modelId] = mapOf(
                    "jobId" to modelId,
                    "kind" to jobKind,
                    "title" to displayName,
                    "state" to "queued",
                    "bytesDownloaded" to 0L,
                    "totalBytes" to estTotal,
                    "message" to "Queued (1 download at a time)"
                )
                acquireWakeLock()
                enterForeground("Queued $displayName", "Waiting in download queue...", 0, modelId)
                emitEvent(activeJobs[modelId]!!)

                downloadExecutor.execute {
                    try {
                        if (bundleFilesJson.isNotBlank()) {
                            runBundleDownload(
                                modelId = modelId,
                                displayName = displayName,
                                fileFormat = fileFormat,
                                category = category,
                                bundleFilesJson = bundleFilesJson,
                                estimatedTotalBytes = estTotal,
                                jobKind = jobKind,
                                wifiOnly = wifiOnlyForCall
                            )
                        } else {
                            runStreamingDownloadWithRetry(
                                modelId = modelId,
                                displayName = displayName,
                                fileFormat = fileFormat,
                                category = category,
                                urlStr = url,
                                expectedSha256 = sha256,
                                estimatedTotalBytes = estTotal,
                                destSubdir = destSubdir,
                                customFileName = customFileName,
                                jobKind = jobKind,
                                wifiOnly = wifiOnlyForCall
                            )
                        }
                    } catch (t: Throwable) {
                        val msg = t.message ?: t.javaClass.simpleName
                        emitInterrupted(
                            modelId = modelId,
                            displayName = displayName,
                            jobKind = jobKind,
                            errMsg = msg,
                            recordIncident = true,
                            errorClass = t.javaClass.simpleName
                        )
                    } finally {
                        cleanupFlags(modelId)
                    }
                }
            }
            ACTION_PAUSE_MODEL_DOWNLOAD -> {
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: return START_NOT_STICKY
                pauseFlags[modelId]?.set(true)
            }
            ACTION_CANCEL_MODEL_DOWNLOAD -> {
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: return START_NOT_STICKY
                cancelFlags[modelId]?.set(true)
            }
            ACTION_UPDATE_JOB -> {
                val jobId = intent.getStringExtra(EXTRA_JOB_ID) ?: return START_NOT_STICKY
                val title = intent.getStringExtra(EXTRA_JOB_TITLE) ?: "LOKARA Background Task"
                val text = intent.getStringExtra(EXTRA_JOB_TEXT) ?: "Working..."
                val progress = intent.getIntExtra(EXTRA_JOB_PROGRESS, -1)
                activeJobs[jobId] = mapOf(
                    "jobId" to jobId,
                    "kind" to "studio_job",
                    "title" to title,
                    "state" to "running",
                    "progress" to progress,
                    "message" to text
                )
                acquireWakeLock()
                enterForeground(title, text, progress, null)
                emitEvent(activeJobs[jobId]!!)
            }
            ACTION_FINISH_JOB -> {
                val jobId = intent.getStringExtra(EXTRA_JOB_ID) ?: return START_NOT_STICKY
                val title = intent.getStringExtra(EXTRA_JOB_TITLE) ?: "LOKARA Task"
                val text = intent.getStringExtra(EXTRA_JOB_TEXT) ?: "Finished"
                val ok = intent.getBooleanExtra(EXTRA_JOB_SUCCESS, true)
                activeJobs.remove(jobId)
                emitEvent(
                    mapOf(
                        "jobId" to jobId,
                        "kind" to "studio_job",
                        "title" to title,
                        "state" to if (ok) "completed" else "failed",
                        "message" to text
                    )
                )
                LokaraNotificationManager.postAlert(
                    this,
                    jobId.hashCode(),
                    if (ok) "$title Complete" else "$title Failed",
                    text
                )
                maybeStopWhenIdle()
            }
        }
        return START_NOT_STICKY
    }

    private fun isSafeRelativeSubdir(subdir: String): Boolean {
        val norm = subdir.replace('\\', '/').trim('/')
        if (norm.isEmpty()) return false
        return norm.split('/').all { seg ->
            seg.isNotEmpty() && seg != "." && seg != ".." && seg.matches(Regex("[a-zA-Z0-9._-]+"))
        }
    }

    private fun isTransientNetworkError(t: Throwable): Boolean {
        return t is SocketTimeoutException ||
            t is UnknownHostException ||
            t is SocketException ||
            t is InterruptedIOException ||
            t is EOFException ||
            (t is IOException && t !is SecurityException)
    }

    private fun sleepInterruptibly(delayMs: Long, pauseFlag: AtomicBoolean, cancelFlag: AtomicBoolean): Boolean {
        var remaining = delayMs
        while (remaining > 0L) {
            if (cancelFlag.get() || pauseFlag.get()) return false
            val step = remaining.coerceAtMost(250L)
            try {
                Thread.sleep(step)
            } catch (_: InterruptedException) {
                return false
            }
            remaining -= step
        }
        return true
    }

    private fun runStreamingDownloadWithRetry(
        modelId: String,
        displayName: String,
        fileFormat: String,
        category: String,
        urlStr: String,
        expectedSha256: String,
        estimatedTotalBytes: Long,
        destSubdir: String,
        customFileName: String,
        jobKind: String,
        wifiOnly: Boolean
    ) {
        val pauseFlag = pauseFlags[modelId] ?: AtomicBoolean(false)
        val cancelFlag = cancelFlags[modelId] ?: AtomicBoolean(false)

        if (!urlStr.startsWith("https://", ignoreCase = true)) {
            emitInterrupted(modelId, displayName, jobKind, "Refused non-HTTPS URL for security.", recordIncident = false)
            cleanupFlags(modelId)
            return
        }

        val safeSubdir = if (isSafeRelativeSubdir(destSubdir)) destSubdir.trim('/') else "models"
        // Keep AI model downloads OUT of app-private filesDir: stage externally then publish to Download/LOKARA/Models/<category>/
        val targetDir = if (jobKind == "model_download") {
            File(getExternalFilesDir(null) ?: filesDir, "model_staging").apply { mkdirs() }
        } else {
            File(filesDir, "lokara_data/$safeSubdir").apply { mkdirs() }
        }
        val baseFileName = if (customFileName.isNotBlank() &&
            !customFileName.contains("..") &&
            !customFileName.contains("/") &&
            !customFileName.contains("\\")
        ) {
            customFileName
        } else {
            "$modelId.$fileFormat"
        }
        val partFile = File(targetDir, "$baseFileName.part")
        val finalFile = File(targetDir, baseFileName)

        // Pre-flight check: avoid DNS spam when offline or on cellular under Wi-Fi-only
        val (hasNet, isWifi) = queryNetworkState(this)
        if (!hasNet) {
            emitPaused(modelId, displayName, jobKind, partFile.length(), estimatedTotalBytes, "Waiting for internet connection")
            cleanupFlags(modelId)
            return
        }
        if (wifiOnly && !isWifi) {
            emitPaused(modelId, displayName, jobKind, partFile.length(), estimatedTotalBytes, "Paused — waiting for Wi-Fi")
            LokaraNotificationManager.postAlert(
                this,
                modelId.hashCode(),
                "$displayName Waiting for Wi-Fi",
                "Download on Wi-Fi only is enabled. Reconnect to Wi-Fi to resume."
            )
            cleanupFlags(modelId)
            return
        }

        val maxAttempts = RETRY_DELAYS_MS.size + 1
        var attempt = 0
        var lastError: Throwable? = null

        while (attempt < maxAttempts) {
            if (cancelFlag.get()) {
                partFile.delete()
                activeJobs.remove(modelId)
                emitEvent(
                    mapOf(
                        "jobId" to modelId,
                        "kind" to jobKind,
                        "state" to "cancelled",
                        "message" to "Cancelled"
                    )
                )
                cleanupFlags(modelId)
                return
            }
            if (pauseFlag.get()) {
                emitPaused(modelId, displayName, jobKind, partFile.length(), estimatedTotalBytes, "Paused — resumable")
                cleanupFlags(modelId)
                return
            }

            try {
                val connectEvent = mapOf(
                    "jobId" to modelId,
                    "kind" to jobKind,
                    "title" to displayName,
                    "state" to "downloading",
                    "bytesDownloaded" to partFile.length(),
                    "totalBytes" to estimatedTotalBytes,
                    "message" to if (attempt == 0) "Connecting to server..." else "Reconnecting (attempt ${attempt + 1}/$maxAttempts)..."
                )
                activeJobs[modelId] = connectEvent
                enterForeground("Connecting $displayName", connectEvent["message"] as String, -1, modelId)
                emitEvent(connectEvent)

                val outcome = runSingleStreamingAttempt(
                    modelId = modelId,
                    displayName = displayName,
                    fileFormat = fileFormat,
                    category = category,
                    baseFileName = baseFileName,
                    urlStr = urlStr,
                    expectedSha256 = expectedSha256,
                    estimatedTotalBytes = estimatedTotalBytes,
                    partFile = partFile,
                    finalFile = finalFile,
                    jobKind = jobKind,
                    wifiOnly = wifiOnly,
                    pauseFlag = pauseFlag,
                    cancelFlag = cancelFlag
                )
                if (outcome == AttemptOutcome.COMPLETED || outcome == AttemptOutcome.PAUSED || outcome == AttemptOutcome.CANCELLED) {
                    cleanupFlags(modelId)
                    return
                }
            } catch (t: Throwable) {
                lastError = t
                if (t is SecurityException || !isTransientNetworkError(t) || attempt >= RETRY_DELAYS_MS.size) {
                    break
                }
                val delayMs = RETRY_DELAYS_MS[attempt]
                attempt++
                val secs = delayMs / 1000L
                val waitMsg = "Connection dropped — retrying in ${secs}s (${attempt}/${RETRY_DELAYS_MS.size})"
                activeJobs[modelId] = mapOf(
                    "jobId" to modelId,
                    "kind" to jobKind,
                    "title" to displayName,
                    "state" to "downloading",
                    "bytesDownloaded" to partFile.length(),
                    "totalBytes" to estimatedTotalBytes,
                    "message" to waitMsg
                )
                enterForeground("Retrying $displayName", waitMsg, -1, modelId)
                emitEvent(activeJobs[modelId]!!)
                if (!sleepInterruptibly(delayMs, pauseFlag, cancelFlag)) {
                    if (cancelFlag.get()) {
                        partFile.delete()
                        activeJobs.remove(modelId)
                        emitEvent(mapOf("jobId" to modelId, "kind" to jobKind, "state" to "cancelled", "message" to "Cancelled"))
                    } else {
                        emitPaused(modelId, displayName, jobKind, partFile.length(), estimatedTotalBytes, "Paused — resumable")
                    }
                    cleanupFlags(modelId)
                    return
                }
                // Check network before next retry attempt
                val (netOk, wifiOk) = queryNetworkState(this)
                if (!netOk) {
                    emitPaused(modelId, displayName, jobKind, partFile.length(), estimatedTotalBytes, "Waiting for internet — resumable")
                    cleanupFlags(modelId)
                    return
                }
                if (wifiOnly && !wifiOk) {
                    emitPaused(modelId, displayName, jobKind, partFile.length(), estimatedTotalBytes, "Paused — waiting for Wi-Fi")
                    cleanupFlags(modelId)
                    return
                }
            }
        }

        val errMsg = lastError?.message ?: lastError?.javaClass?.simpleName ?: "Network interrupted"
        emitInterrupted(modelId, displayName, jobKind, errMsg, recordIncident = true, errorClass = lastError?.javaClass?.simpleName ?: "IOException")
        cleanupFlags(modelId)
    }

    private enum class AttemptOutcome { COMPLETED, PAUSED, CANCELLED }

    private fun runSingleStreamingAttempt(
        modelId: String,
        displayName: String,
        fileFormat: String,
        category: String,
        baseFileName: String,
        urlStr: String,
        expectedSha256: String,
        estimatedTotalBytes: Long,
        partFile: File,
        finalFile: File,
        jobKind: String,
        wifiOnly: Boolean,
        pauseFlag: AtomicBoolean,
        cancelFlag: AtomicBoolean
    ): AttemptOutcome {
        var conn: HttpURLConnection? = null
        try {
            var currentUrl = urlStr
            var existingBytes = if (partFile.exists()) partFile.length() else 0L
            var redirects = 0
            while (true) {
                if (!currentUrl.startsWith("https://", ignoreCase = true)) {
                    throw SecurityException("Redirected to non-HTTPS URL; aborted for security.")
                }
                conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                    // Follow redirects manually so cross-host/relative HF LFS redirects keep headers & HTTPS check
                    instanceFollowRedirects = false
                    connectTimeout = 20_000
                    readTimeout = 30_000
                    setRequestProperty("User-Agent", "Lokara-Android/0.1")
                    setRequestProperty("Accept-Encoding", "identity")
                    if (existingBytes > 0L) {
                        setRequestProperty("Range", "bytes=$existingBytes-")
                    }
                }
                val code = conn.responseCode
                if (code in listOf(301, 302, 303, 307, 308) && redirects < 10) {
                    val nextLoc = conn.getHeaderField("Location") ?: break
                    val resolvedUrl = URL(URL(currentUrl), nextLoc).toString()
                    conn.disconnect()
                    conn = null
                    currentUrl = resolvedUrl
                    redirects++
                    continue
                }
                if (code == 416) {
                    existingBytes = partFile.length()
                    break
                }
                if (code != HttpURLConnection.HTTP_OK && code != HttpURLConnection.HTTP_PARTIAL) {
                    throw IllegalStateException("Server returned HTTP $code")
                }
                val isResume = code == HttpURLConnection.HTTP_PARTIAL
                val contentLen = conn.contentLengthLong
                val totalBytes = when {
                    contentLen > 0L && isResume -> existingBytes + contentLen
                    contentLen > 0L -> contentLen
                    estimatedTotalBytes > 0L -> estimatedTotalBytes
                    else -> 0L
                }
                if (!isResume && partFile.exists()) {
                    partFile.delete()
                    existingBytes = 0L
                }

                var downloaded = existingBytes
                var lastTick = 0L
                var lastNetCheck = System.currentTimeMillis()
                val buf = ByteArray(128 * 1024) // O(1) bounded memory

                RandomAccessFile(partFile, "rw").use { raf ->
                    if (isResume) raf.seek(existingBytes)
                    conn.inputStream.use { input ->
                        while (true) {
                            if (cancelFlag.get()) {
                                partFile.delete()
                                activeJobs.remove(modelId)
                                emitEvent(
                                    mapOf(
                                        "jobId" to modelId,
                                        "kind" to jobKind,
                                        "state" to "cancelled",
                                        "message" to "Cancelled"
                                    )
                                )
                                return AttemptOutcome.CANCELLED
                            }
                            if (pauseFlag.get()) {
                                emitPaused(modelId, displayName, jobKind, downloaded, totalBytes, "Paused — resumable")
                                return AttemptOutcome.PAUSED
                            }

                            val now = System.currentTimeMillis()
                            // Mid-stream Wi-Fi-only guard: pauses cleanly if phone leaves Wi-Fi
                            if (wifiOnly && now - lastNetCheck >= 1_500L) {
                                lastNetCheck = now
                                val (_, isWifiNow) = queryNetworkState(this)
                                if (!isWifiNow) {
                                    emitPaused(
                                        modelId,
                                        displayName,
                                        jobKind,
                                        downloaded,
                                        totalBytes,
                                        "Paused — switched off Wi-Fi"
                                    )
                                    LokaraNotificationManager.postAlert(
                                        this,
                                        modelId.hashCode(),
                                        "$displayName Paused (No Wi-Fi)",
                                        "Switched off Wi-Fi. Partial file saved safely for resume."
                                    )
                                    return AttemptOutcome.PAUSED
                                }
                            }

                            val read = input.read(buf)
                            if (read <= 0) break
                            raf.write(buf, 0, read)
                            downloaded += read

                            if (now - lastTick >= 250L) {
                                lastTick = now
                                val pct = if (totalBytes > 0L) {
                                    ((downloaded * 100L) / totalBytes).toInt().coerceIn(0, 100)
                                } else -1
                                val msg = if (totalBytes > 0L) {
                                    String.format(
                                        Locale.US,
                                        "%.1f / %.1f MB",
                                        downloaded / (1024.0 * 1024.0),
                                        totalBytes / (1024.0 * 1024.0)
                                    )
                                } else {
                                    String.format(Locale.US, "%.1f MB", downloaded / (1024.0 * 1024.0))
                                }
                                activeJobs[modelId] = mapOf(
                                    "jobId" to modelId,
                                    "kind" to jobKind,
                                    "title" to displayName,
                                    "state" to "downloading",
                                    "bytesDownloaded" to downloaded,
                                    "totalBytes" to totalBytes,
                                    "message" to msg
                                )
                                enterForeground("Downloading $displayName", msg, pct, modelId)
                                emitEvent(activeJobs[modelId]!!)
                            }
                        }
                    }
                }
                break
            }

            // Off-thread streaming SHA-256 verification
            val verifyEvent = mapOf(
                "jobId" to modelId,
                "kind" to jobKind,
                "title" to displayName,
                "state" to "verifying",
                "bytesDownloaded" to partFile.length(),
                "totalBytes" to partFile.length(),
                "message" to "Verifying SHA-256 checksum..."
            )
            activeJobs[modelId] = verifyEvent
            enterForeground("Verifying $displayName", "Checking SHA-256 integrity...", -1, modelId)
            emitEvent(verifyEvent)

            val actualSha = sha256OfFile(partFile)
            val expectedTrim = expectedSha256.trim()
            if (expectedTrim.isNotEmpty() && !actualSha.equals(expectedTrim, ignoreCase = true)) {
                partFile.delete()
                throw SecurityException(
                    "SHA-256 mismatch (expected ${expectedTrim.take(8)}..., got ${actualSha.take(8)}...)."
                )
            }

            var finalSize = partFile.length()
            var finalPathLabel = finalFile.absolutePath
            var publishedUri = ""
            var storageKind = "app_private"

            if (jobKind == "model_download") {
                val published = LokaraModelStorageBridge.publishStagedModelToPhoneMemory(
                    context = this,
                    modelId = modelId,
                    category = category,
                    fileName = baseFileName,
                    fileFormat = fileFormat,
                    stagedFile = partFile,
                    sha256 = actualSha
                )
                finalSize = (published["sizeBytes"] as? Long) ?: finalSize
                finalPathLabel = (published["displayPath"] as? String) ?: finalPathLabel
                publishedUri = (published["uri"] as? String) ?: ""
                storageKind = (published["storageKind"] as? String) ?: "media_store"
            } else {
                if (finalFile.exists()) finalFile.delete()
                if (!partFile.renameTo(finalFile)) {
                    partFile.copyTo(finalFile, overwrite = true)
                    partFile.delete()
                }
                finalSize = finalFile.length()
            }
            activeJobs.remove(modelId)

            // Auto-resolve any prior INTERRUPTED download incidents for this item
            LokaraIncidentRecorder.resolveBySubsystemPrefix(this, "Model Downloader ($modelId)")

            emitEvent(
                mapOf(
                    "jobId" to modelId,
                    "kind" to jobKind,
                    "title" to displayName,
                    "state" to "installed",
                    "filePath" to finalPathLabel,
                    "uri" to publishedUri,
                    "storageKind" to storageKind,
                    "bytesDownloaded" to finalSize,
                    "totalBytes" to finalSize,
                    "verifiedSha256" to actualSha,
                    "message" to if (jobKind == "model_download") "Saved to phone memory ($finalPathLabel)" else "Verified & installed"
                )
            )
            LokaraNotificationManager.postAlert(
                this,
                modelId.hashCode(),
                "$displayName Ready",
                if (jobKind == "model_download") {
                    "Saved to phone memory (${String.format("%.1f MB", finalSize / (1024.0 * 1024.0))}). Loads into RAM on demand."
                } else {
                    "Verified and saved offline (${String.format("%.1f MB", finalSize / (1024.0 * 1024.0))})."
                }
            )
            return AttemptOutcome.COMPLETED
        } finally {
            conn?.disconnect()
        }
    }

    /**
     * Downloads a multi-file non-ZIP model bundle (e.g. stock alibaba/MNN 3.2.0
     * SD 1.5 9-file flat layout) directly into external app storage with Range
     * resume, per-file SHA-256 verification, and zero ZIP extraction overhead.
     */
    private fun runBundleDownload(
        modelId: String,
        displayName: String,
        fileFormat: String,
        category: String,
        bundleFilesJson: String,
        estimatedTotalBytes: Long,
        jobKind: String,
        wifiOnly: Boolean
    ) {
        val pauseFlag = pauseFlags[modelId] ?: AtomicBoolean(false)
        val cancelFlag = cancelFlags[modelId] ?: AtomicBoolean(false)
        val safeCat = category.lowercase(Locale.US).replace(Regex("[^a-z0-9_-]"), "_").ifBlank { "image" }
        val safeId = modelId.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val bundleDir = File(
            getExternalFilesDir(null) ?: filesDir,
            "LOKARA/Models/$safeCat/$safeId"
        ).apply { mkdirs() }

        val arr = org.json.JSONArray(bundleFilesJson)
        if (arr.length() == 0) {
            emitInterrupted(modelId, displayName, jobKind, "Bundle manifest is empty.", recordIncident = false)
            return
        }

        data class BundleItem(val fileName: String, val url: String, val sha256: String, val sizeBytes: Long)
        val items = ArrayList<BundleItem>(arr.length())
        for (i in 0 until arr.length()) {
            val obj = arr.getJSONObject(i)
            val fn = obj.optString("fileName", "").trim()
            val u = obj.optString("url", "").trim()
            val s = obj.optString("sha256", "").trim()
            val sz = obj.optLong("sizeBytes", 0L).coerceAtLeast(0L)
            if (fn.isEmpty() || fn.contains("..") || fn.contains("/") || fn.contains("\\")) {
                throw SecurityException("Unsafe filename in bundle manifest: $fn")
            }
            if (!u.startsWith("https://", ignoreCase = true)) {
                throw SecurityException("Refused non-HTTPS URL for $fn")
            }
            items.add(BundleItem(fn, u, s, sz))
        }

        val totalBundleBytes = items.sumOf { it.sizeBytes }.takeIf { it > 0L } ?: estimatedTotalBytes
        val (hasNet, isWifi) = queryNetworkState(this)
        if (!hasNet) {
            emitPaused(modelId, displayName, jobKind, 0L, totalBundleBytes, "Waiting for internet connection")
            return
        }
        if (wifiOnly && !isWifi) {
            emitPaused(modelId, displayName, jobKind, 0L, totalBundleBytes, "Paused — waiting for Wi-Fi")
            LokaraNotificationManager.postAlert(
                this,
                modelId.hashCode(),
                "$displayName Waiting for Wi-Fi",
                "Download on Wi-Fi only is enabled. Reconnect to Wi-Fi to resume."
            )
            return
        }

        var completedBytes = 0L
        val manifestFiles = org.json.JSONArray()

        for ((idx, item) in items.withIndex()) {
            if (cancelFlag.get()) {
                activeJobs.remove(modelId)
                emitEvent(mapOf("jobId" to modelId, "kind" to jobKind, "state" to "cancelled", "message" to "Cancelled"))
                return
            }
            if (pauseFlag.get()) {
                emitPaused(modelId, displayName, jobKind, completedBytes, totalBundleBytes, "Paused at file ${idx + 1}/${items.size} (${item.fileName})")
                return
            }

            val destFile = File(bundleDir, item.fileName)
            val partFile = File(bundleDir, "${item.fileName}.part")

            // Resume fast-path: skip already verified files on disk.
            if (destFile.exists() && destFile.length() > 0L) {
                val existingSha = sha256OfFile(destFile)
                if (item.sha256.isEmpty() || existingSha.equals(item.sha256, ignoreCase = true)) {
                    completedBytes += destFile.length()
                    manifestFiles.put(
                        org.json.JSONObject().apply {
                            put("fileName", item.fileName)
                            put("sizeBytes", destFile.length())
                            put("sha256", existingSha)
                        }
                    )
                    continue
                } else {
                    destFile.delete()
                }
            }

            val fileBaseBytes = completedBytes
            var attempt = 0
            val maxAttempts = RETRY_DELAYS_MS.size + 1
            var lastErr: Throwable? = null
            var downloadedFileOk = false

            while (attempt < maxAttempts && !downloadedFileOk) {
                var conn: HttpURLConnection? = null
                try {
                    var currentUrl = item.url
                    var existingPart = if (partFile.exists()) partFile.length() else 0L
                    var redirects = 0
                    while (true) {
                        if (!currentUrl.startsWith("https://", ignoreCase = true)) {
                            throw SecurityException("Redirected to non-HTTPS URL for ${item.fileName}")
                        }
                        conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                            instanceFollowRedirects = false
                            connectTimeout = 20_000
                            readTimeout = 30_000
                            setRequestProperty("User-Agent", "Lokara-Android/0.1")
                            setRequestProperty("Accept-Encoding", "identity")
                            if (existingPart > 0L) setRequestProperty("Range", "bytes=$existingPart-")
                        }
                        val code = conn.responseCode
                        if (code in listOf(301, 302, 303, 307, 308) && redirects < 10) {
                            val nextLoc = conn.getHeaderField("Location") ?: break
                            val resolved = URL(URL(currentUrl), nextLoc).toString()
                            conn.disconnect()
                            conn = null
                            currentUrl = resolved
                            redirects++
                            continue
                        }
                        if (code == 416) {
                            existingPart = partFile.length()
                            break
                        }
                        if (code != HttpURLConnection.HTTP_OK && code != HttpURLConnection.HTTP_PARTIAL) {
                            throw IllegalStateException("HTTP $code downloading ${item.fileName}")
                        }
                        val isResume = code == HttpURLConnection.HTTP_PARTIAL
                        if (!isResume && partFile.exists()) {
                            partFile.delete()
                            existingPart = 0L
                        }
                        var fileDownloaded = existingPart
                        var lastTick = 0L
                        var lastNetCheck = System.currentTimeMillis()
                        val buf = ByteArray(128 * 1024)
                        RandomAccessFile(partFile, "rw").use { raf ->
                            if (isResume) raf.seek(existingPart)
                            conn.inputStream.use { input ->
                                while (true) {
                                    if (cancelFlag.get()) {
                                        partFile.delete()
                                        activeJobs.remove(modelId)
                                        emitEvent(mapOf("jobId" to modelId, "kind" to jobKind, "state" to "cancelled", "message" to "Cancelled"))
                                        return
                                    }
                                    if (pauseFlag.get()) {
                                        emitPaused(modelId, displayName, jobKind, fileBaseBytes + fileDownloaded, totalBundleBytes, "Paused (${idx + 1}/${items.size}: ${item.fileName})")
                                        return
                                    }
                                    val now = System.currentTimeMillis()
                                    if (wifiOnly && now - lastNetCheck >= 1_500L) {
                                        lastNetCheck = now
                                        val (_, isWifiNow) = queryNetworkState(this)
                                        if (!isWifiNow) {
                                            emitPaused(modelId, displayName, jobKind, fileBaseBytes + fileDownloaded, totalBundleBytes, "Paused — switched off Wi-Fi")
                                            return
                                        }
                                    }
                                    val r = input.read(buf)
                                    if (r <= 0) break
                                    raf.write(buf, 0, r)
                                    fileDownloaded += r
                                    if (now - lastTick >= 250L) {
                                        lastTick = now
                                        val agg = fileBaseBytes + fileDownloaded
                                        val pct = if (totalBundleBytes > 0L) {
                                            ((agg * 100L) / totalBundleBytes).toInt().coerceIn(0, 100)
                                        } else -1
                                        val msg = String.format(
                                            Locale.US,
                                            "File %d/%d (%s) · %.1f / %.1f MB",
                                            idx + 1,
                                            items.size,
                                            item.fileName,
                                            agg / (1024.0 * 1024.0),
                                            totalBundleBytes / (1024.0 * 1024.0)
                                        )
                                        activeJobs[modelId] = mapOf(
                                            "jobId" to modelId,
                                            "kind" to jobKind,
                                            "title" to displayName,
                                            "state" to "downloading",
                                            "bytesDownloaded" to agg,
                                            "totalBytes" to totalBundleBytes,
                                            "message" to msg
                                        )
                                        enterForeground("Downloading $displayName", msg, pct, modelId)
                                        emitEvent(activeJobs[modelId]!!)
                                    }
                                }
                            }
                        }
                        break
                    }

                    val actualSha = sha256OfFile(partFile)
                    if (item.sha256.isNotEmpty() && !actualSha.equals(item.sha256, ignoreCase = true)) {
                        partFile.delete()
                        throw SecurityException("SHA-256 mismatch on ${item.fileName} (got ${actualSha.take(8)}...)")
                    }
                    if (destFile.exists()) destFile.delete()
                    if (!partFile.renameTo(destFile)) {
                        partFile.copyTo(destFile, overwrite = true)
                        partFile.delete()
                    }
                    completedBytes += destFile.length()
                    manifestFiles.put(
                        org.json.JSONObject().apply {
                            put("fileName", item.fileName)
                            put("sizeBytes", destFile.length())
                            put("sha256", actualSha)
                        }
                    )
                    downloadedFileOk = true
                } catch (t: Throwable) {
                    lastErr = t
                    if (t is SecurityException || !isTransientNetworkError(t) || attempt >= RETRY_DELAYS_MS.size) {
                        throw t
                    }
                    val delayMs = RETRY_DELAYS_MS[attempt++]
                    if (!sleepInterruptibly(delayMs, pauseFlag, cancelFlag)) {
                        if (cancelFlag.get()) {
                            activeJobs.remove(modelId)
                            emitEvent(mapOf("jobId" to modelId, "kind" to jobKind, "state" to "cancelled", "message" to "Cancelled"))
                        } else {
                            emitPaused(modelId, displayName, jobKind, completedBytes, totalBundleBytes, "Paused — resumable")
                        }
                        return
                    }
                } finally {
                    conn?.disconnect()
                }
            }
            if (!downloadedFileOk) {
                throw lastErr ?: IOException("Failed downloading ${item.fileName}")
            }
        }

        // Write bundle_manifest.json and inspect/register the completed non-ZIP folder.
        val manifestObj = org.json.JSONObject().apply {
            put("model_id", modelId)
            put("category", safeCat)
            put("bundle_layout", "mnn_sd15_stock")
            put("size_bytes", completedBytes)
            put("files", manifestFiles)
        }
        val manifestFile = File(bundleDir, "bundle_manifest.json")
        manifestFile.writeText(manifestObj.toString())

        val inspection = LokaraModelFormatPipeline.inspect(
            context = this,
            modelId = modelId,
            declaredFormat = fileFormat,
            uriStr = "file://${bundleDir.absolutePath}",
            displayPath = bundleDir.absolutePath
        )
        LokaraModelStorageBridge.recordModelLocation(
            context = this,
            modelId = modelId,
            category = safeCat,
            fileName = bundleDir.name,
            fileFormat = "mnn_bundle",
            uriString = "file://${bundleDir.absolutePath}",
            displayPath = bundleDir.absolutePath,
            sizeBytes = completedBytes,
            sha256 = sha256OfFile(manifestFile),
            storageKind = "external_dir",
            persistableGranted = true,
            status = inspection.compatibilityStatus,
            detectedFormat = inspection.detectedFormat,
            bundleLayout = inspection.bundleLayout,
            recommendedRuntime = inspection.recommendedRuntime,
            statusReason = inspection.reason
        )
        activeJobs.remove(modelId)
        LokaraIncidentRecorder.resolveBySubsystemPrefix(this, "Model Downloader ($modelId)")
        emitEvent(
            mapOf(
                "jobId" to modelId,
                "kind" to jobKind,
                "title" to displayName,
                "state" to if (inspection.isCompatible) "installed" else "interrupted",
                "filePath" to bundleDir.absolutePath,
                "uri" to "file://${bundleDir.absolutePath}",
                "storageKind" to "external_dir",
                "bytesDownloaded" to completedBytes,
                "totalBytes" to completedBytes,
                "verifiedSha256" to sha256OfFile(manifestFile),
                "message" to "Downloaded ${items.size} direct non-ZIP files (${String.format("%.1f MB", completedBytes / (1024.0 * 1024.0))})"
            )
        )
        LokaraNotificationManager.postAlert(
            this,
            modelId.hashCode(),
            "$displayName Ready",
            "Downloaded ${items.size} direct non-ZIP files (${String.format("%.1f MB", completedBytes / (1024.0 * 1024.0))})."
        )
    }

    private fun emitPaused(
        modelId: String,
        displayName: String,
        jobKind: String,
        downloaded: Long,
        totalBytes: Long,
        message: String
    ) {
        activeJobs.remove(modelId)
        emitEvent(
            mapOf(
                "jobId" to modelId,
                "kind" to jobKind,
                "title" to displayName,
                "state" to "paused",
                "bytesDownloaded" to downloaded,
                "totalBytes" to totalBytes,
                "message" to message
            )
        )
    }

    private fun emitInterrupted(
        modelId: String,
        displayName: String,
        jobKind: String,
        errMsg: String,
        recordIncident: Boolean,
        errorClass: String = "IOException"
    ) {
        activeJobs.remove(modelId)
        if (recordIncident) {
            LokaraIncidentRecorder.record(
                context = this,
                incidentId = "DL-${System.currentTimeMillis()}",
                subsystemName = "Model Downloader ($modelId)",
                timestampUtc = "",
                whatHappened = "Download interrupted for $displayName: $errMsg",
                whyItHappened = errorClass,
                whatWasAffected = if (jobKind == "model_download") "AI Model Hub download queue" else "Language pack download queue",
                whatWasDone = "Retried automatically with backoff; kept partial file for safe resume.",
                currentStatus = "INTERRUPTED"
            )
        }
        emitEvent(
            mapOf(
                "jobId" to modelId,
                "kind" to jobKind,
                "title" to displayName,
                "state" to "interrupted",
                "message" to "Interrupted: $errMsg"
            )
        )
        LokaraNotificationManager.postAlert(
            this,
            modelId.hashCode(),
            "$displayName Interrupted",
            "Tap to open LOKARA and resume safely. ($errMsg)"
        )
    }

    private fun cleanupFlags(modelId: String) {
        pauseFlags.remove(modelId)
        cancelFlags.remove(modelId)
        maybeStopWhenIdle()
    }

    private fun sha256OfFile(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(128 * 1024)
        file.inputStream().use { input ->
            while (true) {
                val read = input.read(buf)
                if (read <= 0) break
                digest.update(buf, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    override fun onDestroy() {
        releaseWakeLock()
        downloadExecutor.shutdownNow()
        super.onDestroy()
    }
}
