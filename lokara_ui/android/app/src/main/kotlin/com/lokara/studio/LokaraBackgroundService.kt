package com.lokara.studio

import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Authoritative Android Foreground Service for ALL long-running LOKARA tasks:
 * - Crash-free O(1)-RAM HTTPS AI model downloads (128 KB fixed buffer + Range resume + off-thread SHA-256)
 * - Background world generation, animation baking, video rendering & model export slots
 *
 * Uses partial WakeLock strictly while active, displays live notification progress
 * with Pause/Cancel actions, and streams state events to Flutter via EventChannel.
 */
class LokaraBackgroundService : Service() {
    companion object {
        const val ACTION_START_MODEL_DOWNLOAD = "com.lokara.studio.action.START_MODEL_DOWNLOAD"
        const val ACTION_PAUSE_MODEL_DOWNLOAD = "com.lokara.studio.action.PAUSE_MODEL_DOWNLOAD"
        const val ACTION_CANCEL_MODEL_DOWNLOAD = "com.lokara.studio.action.CANCEL_MODEL_DOWNLOAD"
        const val ACTION_UPDATE_JOB = "com.lokara.studio.action.UPDATE_JOB"
        const val ACTION_FINISH_JOB = "com.lokara.studio.action.FINISH_JOB"

        const val EXTRA_MODEL_ID = "modelId"
        const val EXTRA_DISPLAY_NAME = "displayName"
        const val EXTRA_FILE_FORMAT = "fileFormat"
        const val EXTRA_URL = "url"
        const val EXTRA_SHA256 = "sha256"
        const val EXTRA_SIZE_BYTES = "sizeBytes"
        const val EXTRA_JOB_ID = "jobId"
        const val EXTRA_JOB_TITLE = "jobTitle"
        const val EXTRA_JOB_TEXT = "jobText"
        const val EXTRA_JOB_PROGRESS = "jobProgress"
        const val EXTRA_JOB_SUCCESS = "jobSuccess"

        private const val FG_NOTIFICATION_ID = 4201
        private val mainHandler = Handler(Looper.getMainLooper())
        @Volatile
        var eventSink: EventChannel.EventSink? = null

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
    }

    private val downloadExecutor = Executors.newFixedThreadPool(2)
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
            ACTION_START_MODEL_DOWNLOAD -> {
                val modelId = intent.getStringExtra(EXTRA_MODEL_ID) ?: return START_NOT_STICKY
                val displayName = intent.getStringExtra(EXTRA_DISPLAY_NAME) ?: modelId
                val fileFormat = intent.getStringExtra(EXTRA_FILE_FORMAT) ?: "gguf"
                val url = intent.getStringExtra(EXTRA_URL) ?: return START_NOT_STICKY
                val sha256 = intent.getStringExtra(EXTRA_SHA256) ?: return START_NOT_STICKY
                val estTotal = intent.getLongExtra(EXTRA_SIZE_BYTES, 0L)

                cancelFlags[modelId] = AtomicBoolean(false)
                pauseFlags[modelId] = AtomicBoolean(false)
                activeJobs[modelId] = mapOf(
                    "jobId" to modelId,
                    "kind" to "model_download",
                    "title" to displayName,
                    "state" to "downloading",
                    "bytesDownloaded" to 0L,
                    "totalBytes" to estTotal,
                    "message" to "Connecting over HTTPS..."
                )
                acquireWakeLock()
                enterForeground("Downloading $displayName", "Connecting over HTTPS...", 0, modelId)
                emitEvent(activeJobs[modelId]!!)

                downloadExecutor.execute {
                    runStreamingDownload(modelId, displayName, fileFormat, url, sha256, estTotal)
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

    private fun runStreamingDownload(
        modelId: String,
        displayName: String,
        fileFormat: String,
        urlStr: String,
        expectedSha256: String,
        estimatedTotalBytes: Long
    ) {
        val modelsDir = File(filesDir, "lokara_data/models").apply { mkdirs() }
        val partFile = File(modelsDir, "$modelId.$fileFormat.part")
        val finalFile = File(modelsDir, "$modelId.$fileFormat")
        val pauseFlag = pauseFlags[modelId] ?: AtomicBoolean(false)
        val cancelFlag = cancelFlags[modelId] ?: AtomicBoolean(false)

        var conn: HttpURLConnection? = null
        try {
            var currentUrl = urlStr
            var existingBytes = if (partFile.exists()) partFile.length() else 0L
            var redirects = 0
            while (true) {
                conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                    instanceFollowRedirects = true
                    connectTimeout = 20_000
                    readTimeout = 30_000
                    setRequestProperty("User-Agent", "Lokara-Android/0.1")
                    if (existingBytes > 0L) {
                        setRequestProperty("Range", "bytes=$existingBytes-")
                    }
                }
                val code = conn.responseCode
                if (code in listOf(301, 302, 303, 307, 308) && redirects < 8) {
                    val nextLoc = conn.getHeaderField("Location") ?: break
                    conn.disconnect()
                    currentUrl = nextLoc
                    redirects++
                    continue
                }
                if (code == 416) {
                    // Range already satisfied — verify existing file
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
                val buf = ByteArray(128 * 1024) // O(1) bounded memory — never blows heap!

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
                                        "kind" to "model_download",
                                        "state" to "cancelled",
                                        "message" to "Cancelled"
                                    )
                                )
                                maybeStopWhenIdle()
                                return
                            }
                            if (pauseFlag.get()) {
                                activeJobs.remove(modelId)
                                emitEvent(
                                    mapOf(
                                        "jobId" to modelId,
                                        "kind" to "model_download",
                                        "state" to "paused",
                                        "bytesDownloaded" to downloaded,
                                        "totalBytes" to totalBytes,
                                        "message" to "Paused — resumable"
                                    )
                                )
                                maybeStopWhenIdle()
                                return
                            }
                            val read = input.read(buf)
                            if (read <= 0) break
                            raf.write(buf, 0, read)
                            downloaded += read

                            val now = System.currentTimeMillis()
                            if (now - lastTick >= 250L) {
                                lastTick = now
                                val pct = if (totalBytes > 0L) {
                                    ((downloaded * 100L) / totalBytes).toInt().coerceIn(0, 100)
                                } else -1
                                val msg = if (totalBytes > 0L) {
                                    String.format(
                                        "%.1f / %.1f MB",
                                        downloaded / (1024.0 * 1024.0),
                                        totalBytes / (1024.0 * 1024.0)
                                    )
                                } else {
                                    String.format("%.1f MB", downloaded / (1024.0 * 1024.0))
                                }
                                activeJobs[modelId] = mapOf(
                                    "jobId" to modelId,
                                    "kind" to "model_download",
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

            // Off-thread streaming SHA-256 verification (zero UI thread ANR!)
            val verifyEvent = mapOf(
                "jobId" to modelId,
                "kind" to "model_download",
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
            if (!actualSha.equals(expectedSha256.trim(), ignoreCase = true)) {
                partFile.delete()
                throw SecurityException("SHA-256 mismatch (expected ${expectedSha256.take(8)}..., got ${actualSha.take(8)}...).")
            }

            if (finalFile.exists()) finalFile.delete()
            if (!partFile.renameTo(finalFile)) {
                partFile.copyTo(finalFile, overwrite = true)
                partFile.delete()
            }
            val finalSize = finalFile.length()
            activeJobs.remove(modelId)
            emitEvent(
                mapOf(
                    "jobId" to modelId,
                    "kind" to "model_download",
                    "title" to displayName,
                    "state" to "installed",
                    "filePath" to finalFile.absolutePath,
                    "bytesDownloaded" to finalSize,
                    "totalBytes" to finalSize,
                    "verifiedSha256" to actualSha,
                    "message" to "Verified & installed"
                )
            )
            LokaraNotificationManager.postAlert(
                this,
                modelId.hashCode(),
                "$displayName Ready",
                "Verified SHA-256 and saved offline (${String.format("%.1f MB", finalSize / (1024.0 * 1024.0))})."
            )
        } catch (t: Throwable) {
            activeJobs.remove(modelId)
            val errMsg = t.message ?: t.javaClass.simpleName
            LokaraIncidentRecorder.record(
                context = this,
                incidentId = "DL-${System.currentTimeMillis()}",
                subsystemName = "Model Downloader ($modelId)",
                timestampUtc = "",
                whatHappened = "Download interrupted for $displayName: $errMsg",
                whyItHappened = t.javaClass.simpleName,
                whatWasAffected = "AI Model Hub download queue",
                whatWasDone = "Kept partial file for safe resume (unless checksum failed).",
                currentStatus = "INTERRUPTED"
            )
            emitEvent(
                mapOf(
                    "jobId" to modelId,
                    "kind" to "model_download",
                    "title" to displayName,
                    "state" to "interrupted",
                    "message" to "Interrupted: $errMsg"
                )
            )
            LokaraNotificationManager.postAlert(
                this,
                modelId.hashCode(),
                "$displayName Interrupted",
                "Tap to open Model Hub and resume safely. ($errMsg)"
            )
        } finally {
            conn?.disconnect()
            pauseFlags.remove(modelId)
            cancelFlags.remove(modelId)
            maybeStopWhenIdle()
        }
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
