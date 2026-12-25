package com.lokara.studio

/**
 * Kotlin JNI binding to `liblokara_llama.so` (llama.cpp v1.2.0 arm64-v8a).
 */
object LokaraLlamaRuntime {
    interface TokenCallback {
        fun onToken(piece: String, tokenIndex: Int)
        fun onProgress(message: String)
    }

    val isAvailable: Boolean
    val loadError: String?

    init {
        var ok = false
        var err: String? = null
        try {
            System.loadLibrary("lokara_llama")
            ok = true
        } catch (t: Throwable) {
            err = t.message ?: t.javaClass.simpleName
        }
        isAvailable = ok
        loadError = err
    }

    external fun nativeLoadFromPath(path: String, nCtx: Int, nThreads: Int): Long
    external fun nativeLoadFromFd(fd: Int, nCtx: Int, nThreads: Int): Long
    external fun nativeGenerate(
        handle: Long,
        systemPrompt: String,
        userPrompt: String,
        gbnfGrammar: String,
        maxTokens: Int,
        temperature: Float,
        callback: TokenCallback
    ): Int
    external fun nativeCancel(handle: Long)
    external fun nativeUnload(handle: Long)
    external fun nativeGetProcessRssMb(): Long
    external fun nativeGetLastError(): String
}
