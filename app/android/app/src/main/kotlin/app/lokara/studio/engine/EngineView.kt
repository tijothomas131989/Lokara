package app.lokara.studio.engine

import android.util.Log
import android.view.Surface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * Gives the Rust engine a surface to draw into and tells it when the screen
 * wants a frame. Decides nothing about the picture itself.
 *
 * Runs on the main thread, except [tick].
 */
class EngineView(messenger: BinaryMessenger, private val textures: TextureRegistry) :
    MethodChannel.MethodCallHandler, TextureRegistry.SurfaceProducer.Callback {

    private val channel = MethodChannel(messenger, "app.lokara.studio/engine_view")
    private val clock = FrameClock(::tick)
    private var producer: TextureRegistry.SurfaceProducer? = null
    private var attached = false

    /** False while another app covers ours: nothing is drawn then. */
    var onScreen = false
        set(value) {
            field = value
            updateClock()
        }

    init {
        // Now, before any Dart code runs: whoever loads the library first decides
        // whether it learns about the Android runtime. It is only mapped, not run.
        if (!EngineLibrary.loaded) Log.e(TAG, "The view will stay closed.")
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open", "resize" -> {
                val size = call.arguments as? List<*>
                val width = size?.getOrNull(0) as? Int ?: 0
                val height = size?.getOrNull(1) as? Int ?: 0
                if (width !in 1..MAX_SIDE || height !in 1..MAX_SIDE) {
                    result.error("size", "The 3D view has an impossible size.", null)
                    return
                }
                val target = producer ?: textures.createSurfaceProducer().also {
                    it.setCallback(this)
                    producer = it
                }
                if (attached) release()
                target.setSize(width, height)
                if (connect()) {
                    result.success(target.id())
                } else {
                    close()
                    result.error("attach", "The 3D view could not be opened.", null)
                }
            }
            "close" -> {
                close()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Android gave us a new surface, for example after coming back. */
    override fun onSurfaceAvailable() {
        if (!attached && !connect()) Log.w(TAG, "The view did not come back.")
    }

    /** The surface goes away when this returns, so the engine must let go now. */
    override fun onSurfaceCleanup() = release()

    fun dispose() {
        channel.setMethodCallHandler(null)
        close()
        clock.quit()
    }

    private fun connect(): Boolean {
        val target = producer ?: return false
        attached = EngineLibrary.loaded && attach(target.surface, target.width, target.height)
        updateClock()
        return attached
    }

    private fun release() {
        if (!attached) return
        attached = false
        updateClock()
        detach()
    }

    private fun close() {
        release()
        producer?.release()
        producer = null
    }

    private fun updateClock() {
        clock.running = attached && onScreen
    }

    // Implemented in engine/bridge/src/android.rs.
    private external fun attach(surface: Surface, width: Int, height: Int): Boolean
    private external fun detach()
    private external fun tick(timeNs: Long)

    private companion object {
        const val TAG = "LokaraEngineView"
        const val MAX_SIDE = 8192
    }
}
