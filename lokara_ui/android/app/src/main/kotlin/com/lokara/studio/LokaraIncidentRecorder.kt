package com.lokara.studio

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Persistent PII-masked crash & incident recorder stored under
 * `filesDir/lokara_data/incidents/incidents.json` (max 50 entries).
 */
object LokaraIncidentRecorder {
    private const val MAX_ENTRIES = 50
    private val lock = Any()
    @Volatile
    private var handlerInstalled = false

    private fun ledgerFile(context: Context): File {
        val dir = File(context.filesDir, "lokara_data/incidents")
        if (!dir.exists()) dir.mkdirs()
        return File(dir, "incidents.json")
    }

    private fun maskPaths(raw: String): String {
        return raw
            .replace(Regex("/data/user/0/\\S+"), "<REDACTED_PATH>")
            .replace(Regex("/data/data/\\S+"), "<REDACTED_PATH>")
            .replace(Regex("/storage/emulated/0/\\S+"), "<REDACTED_PATH>")
    }

    private fun nowUtcIso(): String {
        val fmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
        fmt.timeZone = TimeZone.getTimeZone("UTC")
        return fmt.format(Date())
    }

    fun installUncaughtHandler(context: Context) {
        if (handlerInstalled) return
        handlerInstalled = true
        val appCtx = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            try {
                val trace = throwable.stackTrace.take(8)
                    .joinToString(" | ") { "${it.className}.${it.methodName}:${it.lineNumber}" }
                record(
                    context = appCtx,
                    incidentId = "CRASH-${System.currentTimeMillis()}",
                    subsystemName = "Android Native (${thread.name})",
                    timestampUtc = nowUtcIso(),
                    whatHappened = "${throwable.javaClass.simpleName}: ${throwable.message ?: "fatal error"}",
                    whyItHappened = trace.ifBlank { "No stack trace captured." },
                    whatWasAffected = "Application process",
                    whatWasDone = "Recorded synchronously before process exit.",
                    currentStatus = "NATIVE_CRASH"
                )
            } catch (_: Throwable) {
                // Never mask original fatal exception
            }
            previous?.uncaughtException(thread, throwable)
        }
    }

    fun record(
        context: Context,
        incidentId: String,
        subsystemName: String,
        timestampUtc: String,
        whatHappened: String,
        whyItHappened: String,
        whatWasAffected: String,
        whatWasDone: String,
        currentStatus: String
    ) {
        synchronized(lock) {
            try {
                val file = ledgerFile(context)
                val existing = if (file.exists()) {
                    try {
                        JSONArray(file.readText())
                    } catch (_: Throwable) {
                        JSONArray()
                    }
                } else {
                    JSONArray()
                }
                val entry = JSONObject().apply {
                    put("incidentId", incidentId)
                    put("subsystemName", subsystemName)
                    put("timestampUtc", timestampUtc.ifBlank { nowUtcIso() })
                    put("whatHappened", maskPaths(whatHappened).take(400))
                    put("whyItHappened", maskPaths(whyItHappened).take(600))
                    put("whatWasAffected", maskPaths(whatWasAffected).take(160))
                    put("whatWasDone", maskPaths(whatWasDone).take(240))
                    put("currentStatus", currentStatus.take(40))
                    put("howToVerify", "Open Diagnostics -> Incident History to inspect details.")
                }
                val next = JSONArray()
                next.put(entry)
                for (i in 0 until existing.length()) {
                    if (next.length() >= MAX_ENTRIES) break
                    val prev = existing.optJSONObject(i) ?: continue
                    if (prev.optString("incidentId") == incidentId) continue
                    next.put(prev)
                }
                val tmp = File(file.parentFile, "${file.name}.tmp")
                tmp.writeText(next.toString())
                if (file.exists()) file.delete()
                tmp.renameTo(file)
            } catch (_: Throwable) {
                // Best effort persistence
            }
        }
    }

    fun list(context: Context): List<Map<String, String>> {
        synchronized(lock) {
            val file = ledgerFile(context)
            if (!file.exists()) return emptyList()
            return try {
                val arr = JSONArray(file.readText())
                val out = ArrayList<Map<String, String>>(arr.length())
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    out.add(
                        mapOf(
                            "incidentId" to obj.optString("incidentId"),
                            "subsystemName" to obj.optString("subsystemName"),
                            "timestampUtc" to obj.optString("timestampUtc"),
                            "whatHappened" to obj.optString("whatHappened"),
                            "whyItHappened" to obj.optString("whyItHappened"),
                            "whatWasAffected" to obj.optString("whatWasAffected"),
                            "whatWasDone" to obj.optString("whatWasDone"),
                            "currentStatus" to obj.optString("currentStatus"),
                            "howToVerify" to obj.optString("howToVerify")
                        )
                    )
                }
                out
            } catch (_: Throwable) {
                emptyList()
            }
        }
    }

    fun clear(context: Context) {
        synchronized(lock) {
            try {
                val f = ledgerFile(context)
                if (f.exists()) f.delete()
            } catch (_: Throwable) {
            }
        }
    }
}
