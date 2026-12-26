package com.lokara.studio

import android.content.Context
import android.net.Uri
import java.io.File
import java.io.FileOutputStream
import java.util.zip.ZipInputStream

/**
 * Stage 6 foundation: honest native probe + Zip-Slip-safe SD 1.5 `.mnn` bundle
 * validator/stager for `Realistic Vision V6 + LCM` and `CyberRealistic (SD 1.5)`.
 *
 * - Probes cleanly for optional `liblokara_mnn_diffusion.so` / `libMNN.so` without
 *   crashing or bloating the base APK when native MNN is not yet bundled.
 * - Inspects & validates downloaded `.zip` archives on phone memory for required
 *   SD 1.5 diffusion graphs (`text_encoder`, `unet`, `vae_decoder`, `tokenizer`).
 * - Zero fabricated outputs: if native MNN inference libraries are absent, reports
 *   `MNN_RUNTIME_PENDING` honestly with the exact bundle component inventory.
 */
object LokaraMnnRuntime {
    @Volatile var isLibraryLoaded: Boolean = false
        private set
    @Volatile var loadError: String? = null
        private set
    @Volatile private var probed: Boolean = false

    fun ensureProbed(): Boolean {
        if (probed) return isLibraryLoaded
        return synchronized(this) {
            if (probed) return@synchronized isLibraryLoaded
            try {
                System.loadLibrary("MNN")
                System.loadLibrary("lokara_mnn_diffusion")
                isLibraryLoaded = true
                loadError = null
            } catch (t: Throwable) {
                isLibraryLoaded = false
                loadError = "Native libMNN.so / liblokara_mnn_diffusion.so not bundled yet (${t.message ?: t.javaClass.simpleName})."
            } finally {
                probed = true
            }
            isLibraryLoaded
        }
    }

    private fun stageDir(context: Context, modelId: String): File {
        val safe = modelId.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        return File(context.cacheDir, "mnn_bundles/$safe")
    }

    /**
     * Inspects a local `.zip` MNN model bundle in O(1) time via the ZIP central
     * directory without streaming or extracting giant tensors.
     */
    fun inspectBundleZip(context: Context, modelId: String): Map<String, Any?> {
        val verified = LokaraModelStorageBridge.verifyModelLocation(context, modelId)
        val uriStr = (verified["uri"] as? String) ?: ""
        val displayPath = (verified["displayPath"] as? String) ?: ""
        if (uriStr.isBlank() && displayPath.isBlank()) {
            return mapOf(
                "ok" to false,
                "modelId" to modelId,
                "status" to (verified["status"] as? String ?: "MISSING"),
                "reason" to (verified["reason"] as? String ?: "Model archive not found on phone memory."),
                "mnnRuntimeLoaded" to ensureProbed()
            )
        }
        return try {
            val entries = LokaraModelFormatPipeline.readZipEntriesFast(context, uriStr, displayPath)
                ?: return mapOf(
                    "ok" to false,
                    "modelId" to modelId,
                    "status" to "UNREADABLE",
                    "reason" to "Cannot read MNN archive central directory.",
                    "mnnRuntimeLoaded" to ensureProbed()
                )
            var hasTextEncoder = false
            var hasUnet = false
            var hasVae = false
            var hasTokenizer = false
            var totalUncompressedBytes = 0L
            for (e in entries) {
                totalUncompressedBytes += e.uncompressedSize
                val lc = e.path.lowercase()
                if ((lc.contains("text_encoder") || lc.contains("clip")) && lc.endsWith(".mnn")) hasTextEncoder = true
                if (lc.contains("unet") && lc.endsWith(".mnn")) hasUnet = true
                if (lc.contains("vae") && lc.endsWith(".mnn")) hasVae = true
                if (lc.contains("tokenizer") || lc.contains("vocab") || lc.contains("merges")) {
                    hasTokenizer = true
                }
            }
            val inspection = LokaraModelFormatPipeline.inspect(context, modelId, "zip", uriStr, displayPath)
            val complete = inspection.bundleLayout == "mnn_sd15_stock"
            mapOf(
                "ok" to true,
                "modelId" to modelId,
                "bundleLayout" to inspection.bundleLayout,
                "detectedFormat" to inspection.detectedFormat,
                "recommendedRuntime" to inspection.recommendedRuntime,
                "completeSd15Bundle" to complete,
                "hasTextEncoder" to hasTextEncoder,
                "hasUnet" to hasUnet,
                "hasVaeDecoder" to hasVae,
                "hasTokenizer" to hasTokenizer,
                "entryCount" to entries.size,
                "sampleEntries" to entries.map { it.path }.take(12),
                "totalUncompressedMb" to (totalUncompressedBytes / (1024L * 1024L)).toInt(),
                "mnnRuntimeLoaded" to ensureProbed(),
                "mnnRuntimeNote" to (loadError ?: "MNN diffusion runtime ready."),
                "reason" to inspection.reason
            )
        } catch (t: Throwable) {
            mapOf(
                "ok" to false,
                "modelId" to modelId,
                "status" to "ZIP_READ_ERROR",
                "reason" to (t.message ?: t.javaClass.simpleName),
                "mnnRuntimeLoaded" to ensureProbed()
            )
        }
    }

    interface ProgressCallback {
        fun onProgress(percent: Int)
    }

    @JvmStatic
    external fun nativeRunDiffusion(
        modelDir: String,
        prompt: String,
        outputPath: String,
        steps: Int,
        seed: Int,
        callback: ProgressCallback?
    ): Boolean

    val requiredSd15Files: List<String> = LokaraModelFormatPipeline.requiredStockSd15Files

    fun missingSd15Files(dir: File): List<String> =
        requiredSd15Files.filter { name ->
            val f = File(dir, name)
            !f.exists() || f.length() == 0L
        }

    /**
     * Distinguishes stock `alibaba/MNN 3.2.0` SD 1.5 bundles (`text_encoder.mnn`,
     * `unet.mnn`, `vae_decoder.mnn`, `vocab.json`, `merges.txt`) from incompatible
     * `nezumi-ai` bundles (`clip_v2.mnn`, `token_emb.bin`, `pos_emb.bin`,
     * `vae_decoder_fp16.mnn`, `tokenizer.json`).
     */
    fun isNezumiFormatDir(dir: File): Boolean {
        val hasClipV2 = File(dir, "clip_v2.mnn").exists()
        val hasSplitEmb = File(dir, "token_emb.bin").exists() || File(dir, "pos_emb.bin").exists()
        val hasVaeFp16 = File(dir, "vae_decoder_fp16.mnn").exists()
        return hasClipV2 || hasSplitEmb || (hasVaeFp16 && !File(dir, "vae_decoder.mnn").exists())
    }

    /**
     * Delegates to [LokaraModelFormatPipeline.inspect] so SD 1.5 compatibility
     * uses the single unified O(1) format detection pipeline.
     */
    fun inspectArchiveCompatibility(
        context: Context,
        uriStr: String,
        displayPath: String
    ): Pair<String, String>? {
        val inspection = LokaraModelFormatPipeline.inspect(
            context = context,
            modelId = "sd15_bundle",
            declaredFormat = "zip",
            uriStr = uriStr,
            displayPath = displayPath
        )
        return if (inspection.isCompatible) null else Pair(inspection.compatibilityStatus, inspection.reason)
    }

    /**
     * Safely extracts a validated `.zip` MNN archive with Zip-Slip path guard so
     * `liblokara_mnn_diffusion.so` can load `text_encoder.mnn`, `unet.mnn`,
     * `vae_decoder.mnn`, `vocab.json`, and `merges.txt` directly from the stage root.
     * Flattens top-level archive subfolders and caches via `.extracted_ok` marker.
     */
    fun extractBundleSafely(context: Context, modelId: String): File? {
        val verified = LokaraModelStorageBridge.verifyModelLocation(context, modelId)
        val uriStr = (verified["uri"] as? String) ?: ""
        val displayPath = (verified["displayPath"] as? String) ?: ""
        if (uriStr.isBlank() && displayPath.isBlank()) return null

        // Direct non-ZIP directory bundle: use directly in-place with zero extraction/copy.
        if (displayPath.startsWith("/")) {
            val directDir = File(displayPath)
            if (directDir.exists() && directDir.isDirectory && missingSd15Files(directDir).isEmpty()) {
                return directDir
            }
        }

        val outDir = stageDir(context, modelId)
        val marker = File(outDir, ".extracted_ok")
        if (marker.exists() && missingSd15Files(outDir).isEmpty()) {
            return outDir
        }
        if (marker.exists()) {
            try { marker.delete() } catch (_: Throwable) {}
        }

        val canonicalRoot = outDir.canonicalPath
        outDir.mkdirs()

        val stream = when {
            displayPath.startsWith("/") && File(displayPath).canRead() -> File(displayPath).inputStream()
            uriStr.startsWith("content://") -> context.contentResolver.openInputStream(Uri.parse(uriStr))
            else -> null
        } ?: return null

        stream.use { raw ->
            ZipInputStream(raw.buffered(128 * 1024)).use { zis ->
                val buf = ByteArray(128 * 1024)
                var entry = zis.nextEntry
                while (entry != null) {
                    val name = entry.name
                    if (!entry.isDirectory && !name.contains("..") && !name.startsWith("/")) {
                        val baseName = File(name).name
                        // Flatten required SD 1.5 diffusion graphs & tokenizer files directly into outDir.
                        val relTarget = if (baseName in requiredSd15Files) {
                            baseName
                        } else if (baseName.endsWith(".mnn") || baseName.endsWith(".mnn.weight") ||
                            baseName == "tokenizer.json" || baseName == "tokenizer_config.json"
                        ) {
                            baseName
                        } else {
                            name
                        }
                        val target = File(outDir, relTarget)
                        if (target.canonicalPath.startsWith(canonicalRoot)) {
                            target.parentFile?.mkdirs()
                            val tmp = File(target.parentFile, "${target.name}.${System.nanoTime()}.tmp")
                            FileOutputStream(tmp).use { fos ->
                                var read = zis.read(buf)
                                while (read > 0) {
                                    fos.write(buf, 0, read)
                                    read = zis.read(buf)
                                }
                                fos.fd.sync()
                            }
                            if (!tmp.renameTo(target)) {
                                tmp.copyTo(target, overwrite = true)
                                tmp.delete()
                            }
                        }
                    }
                    zis.closeEntry()
                    entry = zis.nextEntry
                }
            }
        }
        if (missingSd15Files(outDir).isEmpty()) {
            try {
                marker.writeText("ok")
            } catch (_: Throwable) {}
        }
        return outDir
    }
}
