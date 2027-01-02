package app.lokara.studio.engine

import android.util.Log

/**
 * The Rust engine as a library. Loading it through Java (and not only from
 * Dart) is what hands it the Android runtime, which the graphics need.
 */
internal object EngineLibrary {
    val loaded: Boolean = try {
        System.loadLibrary("lokara_bridge")
        true
    } catch (e: UnsatisfiedLinkError) {
        Log.e("LokaraEngine", "The 3D engine is missing for this device.", e)
        false
    }
}
