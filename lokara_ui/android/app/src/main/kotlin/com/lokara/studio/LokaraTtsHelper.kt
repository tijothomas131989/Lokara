package com.lokara.studio

import android.content.Context
import android.speech.tts.TextToSpeech
import java.util.Locale

/**
 * Offline Android TextToSpeech system-engine bridge so EVERY world language
 * can speak sample previews immediately, even before an optional neural Piper
 * voice pack is downloaded.
 */
class LokaraTtsHelper(private val context: Context) {
    private var tts: TextToSpeech? = null
    @Volatile private var ready = false
    private var pendingSpeak: Pair<String, String>? = null

    private fun ensureInit(onReady: (() -> Unit)? = null) {
        if (tts != null && ready) {
            onReady?.invoke()
            return
        }
        if (tts == null) {
            tts = TextToSpeech(context.applicationContext) { status ->
                ready = status == TextToSpeech.SUCCESS
                if (ready) {
                    val pending = pendingSpeak
                    pendingSpeak = null
                    if (pending != null) {
                        speakInternal(pending.first, pending.second)
                    }
                    onReady?.invoke()
                }
            }
        }
    }

    fun getAvailableLanguageTags(): List<String> {
        val engine = tts ?: return emptyList()
        if (!ready) return emptyList()
        return try {
            engine.availableLanguages?.map { it.toLanguageTag() }?.sorted() ?: emptyList()
        } catch (_: Throwable) {
            emptyList()
        }
    }

    fun speakPreview(languageCode: String, sampleText: String): Boolean {
        val safeText = sampleText.ifBlank { "Hello from LOKARA." }
        if (tts == null || !ready) {
            pendingSpeak = Pair(languageCode, safeText)
            ensureInit()
            return true
        }
        return speakInternal(languageCode, safeText)
    }

    private fun speakInternal(languageCode: String, text: String): Boolean {
        val engine = tts ?: return false
        return try {
            val locale = Locale.forLanguageTag(languageCode.replace('_', '-'))
            val avail = engine.isLanguageAvailable(locale)
            if (avail == TextToSpeech.LANG_MISSING_DATA || avail == TextToSpeech.LANG_NOT_SUPPORTED) {
                engine.language = Locale.US
            } else {
                engine.language = locale
            }
            engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "lokara_preview_${System.currentTimeMillis()}")
            true
        } catch (_: Throwable) {
            false
        }
    }

    fun stop() {
        try {
            tts?.stop()
        } catch (_: Throwable) {
        }
    }

    fun shutdown() {
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Throwable) {
        }
        tts = null
        ready = false
    }
}
