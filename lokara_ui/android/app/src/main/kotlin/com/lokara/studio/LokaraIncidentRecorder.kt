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
    private const val DEDUPE_WINDOW_MS = 60_000L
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

    private fun parseIsoMillis(iso: String): Long? {
        if (iso.isBlank()) return null
        return try {
            val fmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            fmt.timeZone = TimeZone.getTimeZone("UTC")
            fmt.parse(iso)?.time
        } catch (_: Throwable) {
            null
        }
    }

    private fun writeAtomic(file: File, arr: JSONArray) {
        val tmp = File(file.parentFile, "${file.name}.tmp")
        tmp.writeText(arr.toString())
        if (file.exists()) file.delete()
        tmp.renameTo(file)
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
                val maskedWhat = maskPaths(whatHappened).take(400)
                val maskedWhy = maskPaths(whyItHappened).take(600)
                val ts = timestampUtc.ifBlank { nowUtcIso() }
                val nowMs = parseIsoMillis(ts) ?: System.currentTimeMillis()

                // Deduplicate identical incidents within a 60s window
                for (i in 0 until existing.length()) {
                    val prev = existing.optJSONObject(i) ?: continue
                    val prevSub = prev.optString("subsystemName")
                    val prevWhat = prev.optString("whatHappened")
                    val prevMs = parseIsoMillis(prev.optString("timestampUtc")) ?: 0L
                    if (prevSub == subsystemName &&
                        prevWhat == maskedWhat &&
                        (nowMs - prevMs) in 0L..DEDUPE_WINDOW_MS
                    ) {
                        val count = prev.optInt("repeatCount", 1) + 1
                        prev.put("timestampUtc", ts)
                        prev.put("repeatCount", count)
                        prev.put("currentStatus", currentStatus.take(40))
                        prev.put("whyItHappened", maskedWhy)
                        prev.put("whatWasDone", maskPaths(whatWasDone).take(240))
                        writeAtomic(file, existing)
                        return
                    }
                }

                val entry = JSONObject().apply {
                    put("incidentId", incidentId)
                    put("subsystemName", subsystemName)
                    put("timestampUtc", ts)
                    put("whatHappened", maskedWhat)
                    put("whyItHappened", maskedWhy)
                    put("whatWasAffected", maskPaths(whatWasAffected).take(160))
                    put("whatWasDone", maskPaths(whatWasDone).take(240))
                    put("currentStatus", currentStatus.take(40))
                    put("repeatCount", 1)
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
                writeAtomic(file, next)
            } catch (_: Throwable) {
                // Best effort persistence
            }
        }
    }

    /**
     * Marks previously INTERRUPTED incidents whose subsystem starts with [subsystemPrefix]
     * as RESOLVED (e.g., once a model download finishes SHA-256 verification).
     */
    fun resolveBySubsystemPrefix(context: Context, subsystemPrefix: String): Int {
        if (subsystemPrefix.isBlank()) return 0
        synchronized(lock) {
            val file = ledgerFile(context)
            if (!file.exists()) return 0
            return try {
                val arr = JSONArray(file.readText())
                var changed = 0
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val sub = obj.optString("subsystemName")
                    val st = obj.optString("currentStatus").uppercase(Locale.US)
                    if (sub.startsWith(subsystemPrefix) && st != "RESOLVED" && st != "NATIVE_CRASH") {
                        obj.put("currentStatus", "RESOLVED")
                        obj.put("whatWasDone", "Recovered cleanly and verified offline (${nowUtcIso()}).")
                        changed++
                    }
                }
                if (changed > 0) writeAtomic(file, arr)
                changed
            } catch (_: Throwable) {
                0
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
                    val count = obj.optInt("repeatCount", 1)
                    val whatRaw = obj.optString("whatHappened")
                    val whatDisplay = if (count > 1) "$whatRaw (×$count)" else whatRaw
                    out.add(
                        mapOf(
                            "incidentId" to obj.optString("incidentId"),
                            "subsystemName" to obj.optString("subsystemName"),
                            "timestampUtc" to obj.optString("timestampUtc"),
                            "whatHappened" to whatDisplay,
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
